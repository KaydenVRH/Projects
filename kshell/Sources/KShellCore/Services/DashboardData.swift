import EventKit
import Foundation

/// Everything the dashboard shows that isn't already live elsewhere in the
/// shell: the weather, today's calendar, the state of your repositories, the
/// batteries of things around the Mac, and the Mac's own load.
///
/// Nothing here polls while the dashboard is closed. Opening it refreshes what
/// has gone stale (the weather keeps for a quarter of an hour, the rest is
/// re-read every time), and the system figures tick while it stays open.
final class DashboardData: ObservableObject {
    struct Weather: Equatable {
        struct Day: Equatable {
            var date: Date
            var high: Int
            var low: Int
            var code: Int
        }
        var place: String
        var temperature: Int
        var feelsLike: Int
        var summary: String
        var code: Int
        var humidity: Int
        var wind: Int
        var sunrise: String
        var sunset: String
        var days: [Day]
    }

    struct Event: Equatable, Identifiable {
        var id: String
        var title: String
        var start: Date
        var end: Date
        var allDay: Bool
        var colour: CGColor?
    }

    enum CalendarAccess: Equatable { case unknown, granted, denied }

    struct Repo: Equatable, Identifiable {
        var id: String { path }
        var path: String
        var name: String
        var branch: String
        var changes: Int
        var ahead: Int
        var behind: Int
        var lastCommit: Date?
        var subject: String

        var clean: Bool { changes == 0 && ahead == 0 && behind == 0 }
    }

    struct Device: Equatable, Identifiable {
        enum Kind: String { case mac, phone, watch, headphones, gamepad, mouse, keyboard, other }
        var id: String { name }
        var name: String
        var kind: Kind
        /// 0…100, or nil when the device doesn't say.
        var battery: Int?
        var charging: Bool
    }

    struct System: Equatable {
        var cpu: Double = 0
        var memory: Double = 0
        var diskFree: Int64 = 0
        var diskTotal: Int64 = 0
        var uptime: TimeInterval = 0
    }

    @Published private(set) var weather: Weather?
    @Published private(set) var weatherFailed = false
    @Published private(set) var events: [Event] = []
    @Published private(set) var calendarAccess: CalendarAccess = .unknown
    @Published private(set) var repos: [Repo] = []
    @Published private(set) var devices: [Device] = []
    @Published private(set) var system = System()

    var location = ""
    var repoRoots: [String] = ["~/programs", "~/dotfiles"]
    /// FlickLock's Mac server, which hears the iPhone's and the Watch's
    /// batteries when they check in.
    var flickLock = URL(string: "http://127.0.0.1:8765/devices")!

    private let queue = DispatchQueue(label: "kshell.dashboard", qos: .utility, attributes: .concurrent)
    private let store = EKEventStore()
    private var weatherFetched: Date?
    private var ticker: DispatchSourceTimer?
    private var cpuSample: host_cpu_load_info?
    private var storeObserver: NSObjectProtocol?

    // MARK: - lifecycle

    func start() {
        refresh()
        guard ticker == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: 2)
        timer.setEventHandler { [weak self] in self?.sampleSystem() }
        timer.resume()
        ticker = timer
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in self?.loadEvents() }
    }

    func stop() {
        ticker?.cancel()
        ticker = nil
        if let storeObserver { NotificationCenter.default.removeObserver(storeObserver) }
        storeObserver = nil
    }

    /// Re-read everything; `force` refetches the weather too.
    func refresh(force: Bool = false) {
        if force || weather == nil || weatherFetched.map({ Date().timeIntervalSince($0) > 900 }) ?? true {
            loadWeather()
        }
        loadEvents()
        loadRepos()
        loadDevices()
        sampleSystem()
    }

    // MARK: - weather

    /// wttr.in, which finds you by your address when no place is configured,
    /// so it needs neither a key nor Location Services.
    private func loadWeather() {
        weatherFetched = Date()
        let place = location.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        guard let url = URL(string: "https://wttr.in/\(place)?format=j1") else { return }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("curl/8", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            let parsed = data.flatMap(Self.parseWeather)
            DispatchQueue.main.async {
                guard let self else { return }
                if let parsed { self.weather = parsed }
                self.weatherFailed = parsed == nil
                // Try again on the next open rather than in 15 minutes.
                if parsed == nil { self.weatherFetched = nil }
            }
        }.resume()
    }

    static func parseWeather(_ data: Data) -> Weather? {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let now = (root["current_condition"] as? [[String: Any]])?.first,
            let days = root["weather"] as? [[String: Any]]
        else { return nil }
        func int(_ any: Any?) -> Int { Int(any as? String ?? "") ?? 0 }
        func first(_ any: Any?, _ key: String = "value") -> String {
            ((any as? [[String: Any]])?.first?[key] as? String) ?? ""
        }
        let area = (root["nearest_area"] as? [[String: Any]])?.first
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd"
        format.locale = Locale(identifier: "en_US_POSIX")
        let astronomy = (days.first?["astronomy"] as? [[String: Any]])?.first ?? [:]
        return Weather(
            place: first(area?["areaName"]),
            temperature: int(now["temp_C"]),
            feelsLike: int(now["FeelsLikeC"]),
            summary: first(now["weatherDesc"]).trimmingCharacters(in: .whitespaces),
            code: int(now["weatherCode"]),
            humidity: int(now["humidity"]),
            wind: int(now["windspeedKmph"]),
            sunrise: Self.shortTime(astronomy["sunrise"] as? String),
            sunset: Self.shortTime(astronomy["sunset"] as? String),
            days: days.compactMap { day in
                guard let date = format.date(from: day["date"] as? String ?? "") else { return nil }
                // Midday stands for the whole day.
                let hourly = day["hourly"] as? [[String: Any]] ?? []
                let noon = hourly.count > 4 ? hourly[4] : hourly.first
                return Weather.Day(date: date, high: int(day["maxtempC"]), low: int(day["mintempC"]),
                                   code: int(noon?["weatherCode"]))
            }
        )
    }

    /// "08:20 AM" in the user's own clock style.
    private static func shortTime(_ text: String?) -> String {
        guard let text else { return "" }
        let input = DateFormatter()
        input.locale = Locale(identifier: "en_US_POSIX")
        input.dateFormat = "hh:mm a"
        guard let date = input.date(from: text) else { return text }
        return date.formatted(.dateTime.hour().minute())
    }

    /// An SF Symbol for one of wttr.in's (WorldWeatherOnline's) codes.
    static func symbol(for code: Int, night: Bool = false) -> String {
        switch code {
        case 113: return night ? "moon.stars.fill" : "sun.max.fill"
        case 116: return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case 119, 122: return "cloud.fill"
        case 143, 248, 260: return "cloud.fog.fill"
        case 176, 263, 266, 293, 296, 353: return "cloud.drizzle.fill"
        case 299, 302, 305, 308, 356, 359: return "cloud.heavyrain.fill"
        case 179, 182, 185, 281, 284, 311, 314, 317, 320, 362, 365, 374, 377: return "cloud.sleet.fill"
        case 227, 230, 323, 326, 329, 332, 335, 338, 368, 371, 350: return "cloud.snow.fill"
        case 200, 386, 389, 392, 395: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    // MARK: - calendar

    func requestCalendar() {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.calendarAccess = granted ? .granted : .denied
                if granted { self?.loadEvents() }
            }
        }
    }

    /// What's left of today and all of tomorrow.
    private func loadEvents() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: calendarAccess = .granted
        case .notDetermined: calendarAccess = .unknown; return
        default: calendarAccess = .denied; return
        }
        let store = store
        queue.async { [weak self] in
            let calendar = Calendar.autoupdatingCurrent
            let now = Date()
            let end = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now)) ?? now
            let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
            let events = store.events(matching: predicate)
                .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
                .sorted { calendar.startOfDay(for: $0.startDate) < calendar.startOfDay(for: $1.startDate) }
                .prefix(8)
                .map { event in
                    Event(id: event.calendarItemExternalIdentifier ?? event.eventIdentifier ?? UUID().uuidString,
                          title: event.title ?? "",
                          start: event.startDate, end: event.endDate, allDay: event.isAllDay,
                          colour: event.calendar?.cgColor)
                }
            DispatchQueue.main.async { self?.events = Array(events) }
        }
    }

    // MARK: - repositories

    /// Every git repository a level or two under the configured roots, the
    /// ones needing attention first.
    private func loadRepos() {
        let roots = repoRoots.map { KShellPaths.resolve($0).path }
        queue.async { [weak self] in
            var paths: [String] = []
            for root in roots {
                let found = Shell.capture(
                    "find \(Shell.quote(root)) -maxdepth 3 -name .git -not -path '*/.build/*' -not -path '*/node_modules/*' 2>/dev/null",
                    timeout: 5)
                paths += found.split(separator: "\n").map { String($0.dropLast(5)) }
            }
            let repos = Set(paths).sorted().compactMap(Self.inspect)
                .sorted { a, b in
                    if a.clean != b.clean { return !a.clean }
                    return (a.lastCommit ?? .distantPast) > (b.lastCommit ?? .distantPast)
                }
            DispatchQueue.main.async { self?.repos = repos }
        }
    }

    private static func inspect(_ path: String) -> Repo? {
        let quoted = Shell.quote(path)
        let status = Shell.capture("git -C \(quoted) status --porcelain=v2 --branch 2>/dev/null", timeout: 5)
        guard !status.isEmpty else { return nil }
        var repo = Repo(path: path, name: URL(fileURLWithPath: path).lastPathComponent,
                        branch: "", changes: 0, ahead: 0, behind: 0, lastCommit: nil, subject: "")
        for line in status.split(separator: "\n") {
            if line.hasPrefix("# branch.head ") {
                repo.branch = String(line.dropFirst(14))
            } else if line.hasPrefix("# branch.ab ") {
                let parts = line.dropFirst(12).split(separator: " ")
                repo.ahead = parts.first.flatMap { Int($0.dropFirst()) } ?? 0
                repo.behind = parts.dropFirst().first.flatMap { Int($0.dropFirst()) } ?? 0
            } else if !line.hasPrefix("#") {
                repo.changes += 1
            }
        }
        let log = Shell.capture("git -C \(quoted) log -1 --format='%ct%x09%s' 2>/dev/null", timeout: 5)
        let fields = log.split(separator: "\t", maxSplits: 1)
        if let stamp = fields.first.flatMap({ Double($0) }) { repo.lastCommit = Date(timeIntervalSince1970: stamp) }
        if fields.count > 1 { repo.subject = String(fields[1]) }
        return repo
    }

    // MARK: - devices

    private func loadDevices() {
        let flickLock = flickLock
        queue.async { [weak self] in
            var devices: [Device] = []
            let mac = SystemMetrics.battery()
            if mac.present {
                devices.append(Device(name: Host.current().localizedName ?? "Mac", kind: .mac,
                                      battery: mac.percent, charging: mac.charging))
            }
            devices += Self.flickLockDevices(flickLock)
            devices += Self.bluetoothDevices()
            DispatchQueue.main.async { self?.devices = devices }
        }
    }

    /// Connected Bluetooth devices, with whatever batteries they report
    /// (AirPods give each bud and the case; the lowest bud stands for them).
    private static func bluetoothDevices() -> [Device] {
        let json = Shell.capture("system_profiler SPBluetoothDataType -json 2>/dev/null", timeout: 6)
        guard
            let root = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
            let controller = (root["SPBluetoothDataType"] as? [[String: Any]])?.first,
            let connected = controller["device_connected"] as? [[String: [String: Any]]]
        else { return [] }
        return connected.flatMap { $0 }.map { name, info in
            let levels = ["device_batteryLevelMain", "device_batteryLevelLeft", "device_batteryLevelRight",
                          "device_batteryLevel"]
                .compactMap { (info[$0] as? String).flatMap { Int($0.dropLast()) } }
            let kind: Device.Kind
            switch (info["device_minorType"] as? String ?? "").lowercased() {
            case "headphones", "headset", "speaker": kind = .headphones
            case "gamepad": kind = .gamepad
            case "mouse", "trackpad": kind = .mouse
            case "keyboard": kind = .keyboard
            default: kind = .other
            }
            return Device(name: name, kind: kind, battery: levels.min(), charging: false)
        }
        .sorted { $0.name < $1.name }
    }

    /// The iPhone and Watch, as FlickLock last heard from them. Gone after an
    /// hour of silence, since a battery that old says little.
    private static func flickLockDevices(_ url: URL) -> [Device] {
        var request = URLRequest(url: url, timeoutInterval: 1)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let done = DispatchSemaphore(value: 0)
        var body: Data?
        URLSession.shared.dataTask(with: request) { data, response, _ in
            if (response as? HTTPURLResponse)?.statusCode == 200 { body = data }
            done.signal()
        }.resume()
        _ = done.wait(timeout: .now() + 1.5)
        guard
            let body,
            let list = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["devices"] as? [[String: Any]]
        else { return [] }
        let now = Date().timeIntervalSince1970
        return list.compactMap { entry in
            guard let name = entry["name"] as? String,
                  let seen = entry["seen"] as? Double, now - seen < 3600 else { return nil }
            let level = (entry["battery"] as? Double).map { Int(($0 * 100).rounded()) }
            return Device(name: name, kind: Device.Kind(rawValue: entry["kind"] as? String ?? "") ?? .other,
                          battery: level, charging: entry["charging"] as? Bool ?? false)
        }
    }

    // MARK: - system

    private func sampleSystem() {
        var next = System()
        next.cpu = SystemMetrics.cpuUsage(previous: &cpuSample)
        next.memory = SystemMetrics.memoryUsage()
        next.uptime = ProcessInfo.processInfo.systemUptime
        if let values = try? URL(fileURLWithPath: "/").resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) {
            next.diskFree = values.volumeAvailableCapacityForImportantUsage ?? 0
            next.diskTotal = Int64(values.volumeTotalCapacity ?? 0)
        }
        if next != system { system = next }
    }
}
