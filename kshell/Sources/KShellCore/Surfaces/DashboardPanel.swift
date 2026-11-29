import AppKit
import SwiftUI

/// The dashboard: the day at a glance, dropped from under the bar. The time,
/// the weather, what's on today, what's playing, which repositories need
/// attention, and the batteries and load of everything around the Mac.
/// Opened with `kshell trigger dashboard_toggle`; r refreshes, esc closes.
final class DashboardPanel {
    private let overlay: OverlayLauncher
    private let data = DashboardData()

    /// `below` is how far down a screen's bar reaches, so the dashboard
    /// drops from under it rather than over it.
    init(viewModel: BarViewModel, margin: CGFloat, config: DashboardConfig, below: @escaping (NSScreen) -> CGFloat?) {
        data.location = config.location
        data.repoRoots = config.repos
        let data = data
        overlay = OverlayLauncher(
            viewModel: viewModel,
            edge: .top,
            margin: margin,
            size: { screen in
                NSSize(width: min(screen.frame.width * 0.62, 880), height: min(screen.frame.height * 0.78, 610))
            },
            content: { onClose in
                AnyView(DashboardView(viewModel: viewModel, data: data, media: .shared, onClose: onClose))
            }
        )
        overlay.marginOn = { screen in below(screen) ?? margin }
        overlay.onShow = {
            data.start()
            MediaMonitor.shared.start()
        }
        overlay.onHide = {
            data.stop()
            MediaMonitor.shared.stop()
        }
    }

    func toggle() { overlay.toggle() }
    func show() { overlay.show() }
    func hide() { overlay.hide() }
}

struct DashboardView: View {
    @ObservedObject var viewModel: BarViewModel
    @ObservedObject var data: DashboardData
    @ObservedObject var media: MediaMonitor
    let onClose: () -> Void

    @FocusState private var focused: Bool

    private var palette: KitPalette { KitPalette(theme: viewModel.theme, bar: viewModel.appearance) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    DashClock(palette: palette, weather: data.weather)
                        .dashCard(palette, index: 0)
                    DashWeather(weather: data.weather, failed: data.weatherFailed, palette: palette)
                        .frame(width: 300)
                        .dashCard(palette, index: 1)
                }
                .frame(height: 150)
                HStack(spacing: 10) {
                    DashAgenda(events: data.events, access: data.calendarAccess, palette: palette,
                               request: data.requestCalendar)
                        .dashCard(palette, index: 2)
                    DashNowPlaying(state: media.state, palette: palette)
                        .frame(width: 300)
                        .dashCard(palette, index: 3)
                }
                HStack(spacing: 10) {
                    DashRepos(repos: data.repos, palette: palette)
                        .dashCard(palette, index: 4)
                    DashDevices(devices: data.devices, system: data.system, palette: palette)
                        .frame(width: 300)
                        .dashCard(palette, index: 5)
                }
            }
            .padding(14)
            KitFooter(hints: [("r", "refresh"), ("space", "play/pause"), ("esc", "close")], palette: palette) {
                Text(viewModel.theme.name ?? "kshell")
                    .font(.custom(palette.font, size: 10.5))
                    .foregroundColor(palette.dim)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(PanelSurface(viewModel: viewModel, edge: .top, fallback: SheetShape(radius: 22, corners: .bottom)))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPressOnce("r") { data.refresh(force: true); return .handled }
        .onKeyPress(.space) { MediaMonitor.shared.control(.playPause); return .handled }
        .onKeyPress(.escape) { onClose(); return .handled }
        .onExitCommand { onClose() }
        .onAppear { focused = true }
        .onPanelKey { focused = true }
    }
}

// MARK: - cards

/// A card's outline in the theme's own geometry.
private func dashShape(_ palette: KitPalette, radius: CGFloat = 16) -> AnyShape {
    if palette.neon { return AnyShape(SlantShape(slant: 10)) }
    if palette.hud { return AnyShape(ChamferShape(cut: 10)) }
    return AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
}

private struct DashCard: ViewModifier {
    let palette: KitPalette
    let index: Int

    func body(content: Content) -> some View {
        let shape = dashShape(palette)
        content
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                shape.fill(LinearGradient(
                    colors: [palette.accent.opacity(0.09), palette.foreground.opacity(0.035)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                shape.stroke(LinearGradient(
                    colors: [palette.accent.opacity(palette.neon || palette.hud ? 0.55 : 0.28),
                             palette.highlight.opacity(0.08)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
            .clipShape(shape)
            .cascade(index)
    }
}

private extension View {
    func dashCard(_ palette: KitPalette, index: Int) -> some View {
        modifier(DashCard(palette: palette, index: index))
    }
}

/// A card's label: a small icon and the name in capitals.
private struct DashLabel<Trailing: View>: View {
    let icon: String
    let title: String
    let palette: KitPalette
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(palette.accent)
                .shadow(color: palette.accent.opacity(0.7), radius: 3)
            Text(title.uppercased())
                .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                .tracking(1.4)
                .foregroundColor(palette.highlight.opacity(0.85))
            Spacer(minLength: 4)
            trailing
        }
        .padding(.bottom, 8)
    }
}

extension DashLabel where Trailing == EmptyView {
    init(icon: String, title: String, palette: KitPalette) {
        self.init(icon: icon, title: title, palette: palette) { EmptyView() }
    }
}

/// A thin bar filling to `value` (0…1) in the accent.
private struct DashMeter: View {
    let value: Double
    let palette: KitPalette
    var warn = 0.85

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.foreground.opacity(0.1))
                Capsule()
                    .fill(LinearGradient(colors: value > warn ? [.orange, .red] : [palette.accent, palette.highlight],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(3, geo.size.width * min(max(value, 0), 1)))
                    .shadow(color: palette.accent.opacity(0.6), radius: 3)
                    .animation(.kLayout, value: value)
            }
        }
        .frame(height: 4)
    }
}

/// A quiet line saying why a card is empty.
private struct DashNote: View {
    let text: String
    let palette: KitPalette

    var body: some View {
        Text(text)
            .font(.custom(palette.font, size: 11.5))
            .foregroundColor(palette.dim)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - the time

private struct DashClock: View {
    let palette: KitPalette
    let weather: DashboardData.Weather?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let calendar = Calendar.autoupdatingCurrent
            let progress = now.timeIntervalSince(calendar.startOfDay(for: now)) / 86_400
            VStack(alignment: .leading, spacing: 0) {
                Text(greeting(now).uppercased())
                    .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                    .tracking(1.4)
                    .foregroundColor(palette.highlight.opacity(0.85))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    let time = now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                    if palette.neon {
                        ChromaText(text: time, font: .system(size: 54, weight: .black).italic().monospacedDigit(),
                                   magenta: palette.accent, cyan: palette.highlight, foreground: palette.foreground)
                    } else {
                        Text(time)
                            .font(.system(size: 54, weight: .bold).monospacedDigit())
                            .foregroundColor(palette.foreground)
                            .shadow(color: palette.accent.opacity(0.35), radius: 10)
                    }
                    Text(now.formatted(.dateTime.second(.twoDigits)))
                        .font(.system(size: 18, weight: .bold).monospacedDigit())
                        .foregroundColor(palette.accent)
                        .contentTransition(.numericText())
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(now.formatted(.dateTime.weekday(.wide)))
                            .font(.custom(palette.font, size: 15).weight(.bold))
                            .foregroundColor(palette.foreground)
                        Text(now.formatted(.dateTime.day().month(.wide).year()))
                            .font(.custom(palette.font, size: 11.5))
                            .foregroundColor(palette.dim)
                    }
                }
                Spacer(minLength: 6)
                HStack(spacing: 8) {
                    DashMeter(value: progress, palette: palette, warn: 2)
                    Text("\(Int(progress * 100))% of today")
                        .font(.custom(palette.font, size: 10))
                        .foregroundColor(palette.dim)
                        .fixedSize()
                    if let weather, !weather.sunset.isEmpty {
                        Label(weather.sunset, systemImage: "sunset.fill")
                            .font(.custom(palette.font, size: 10))
                            .foregroundColor(palette.dim)
                            .fixedSize()
                    }
                }
            }
        }
    }

    private func greeting(_ now: Date) -> String {
        switch Calendar.autoupdatingCurrent.component(.hour, from: now) {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        case 18..<23: return "Good evening"
        default: return "Up late"
        }
    }
}

// MARK: - the weather

private struct DashWeather: View {
    let weather: DashboardData.Weather?
    let failed: Bool
    let palette: KitPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DashLabel(icon: "location.fill", title: weather?.place ?? "Weather", palette: palette)
            if let weather {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: DashboardData.symbol(for: weather.code, night: night))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 34))
                        .shadow(color: palette.accent.opacity(0.4), radius: 6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(weather.temperature)°")
                            .font(.system(size: 30, weight: .bold).monospacedDigit())
                            .foregroundColor(palette.foreground)
                        Text(weather.summary)
                            .font(.custom(palette.font, size: 11))
                            .foregroundColor(palette.dim)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 3) {
                        detail("thermometer.medium", "feels \(weather.feelsLike)°")
                        detail("humidity.fill", "\(weather.humidity)%")
                        detail("wind", "\(weather.wind) km/h")
                    }
                }
                Spacer(minLength: 6)
                HStack(spacing: 0) {
                    ForEach(weather.days.prefix(3), id: \.date) { day in
                        HStack(spacing: 5) {
                            Text(Calendar.autoupdatingCurrent.isDateInToday(day.date)
                                 ? "Today" : day.date.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.custom(palette.font, size: 10).weight(.bold))
                                .foregroundColor(palette.highlight.opacity(0.85))
                            Image(systemName: DashboardData.symbol(for: day.code))
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 11))
                            Text("\(day.high)°/\(day.low)°")
                                .font(.custom(palette.font, size: 10).monospacedDigit())
                                .foregroundColor(palette.dim)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } else {
                DashNote(text: failed ? "No weather — offline?" : "Looking outside…", palette: palette)
            }
        }
    }

    private var night: Bool {
        let hour = Calendar.autoupdatingCurrent.component(.hour, from: Date())
        return hour < 7 || hour >= 18
    }

    private func detail(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text).font(.custom(palette.font, size: 10.5).monospacedDigit())
            Image(systemName: icon).font(.system(size: 9)).frame(width: 12)
        }
        .foregroundColor(palette.dim)
    }
}

// MARK: - today

private struct DashAgenda: View {
    let events: [DashboardData.Event]
    let access: DashboardData.CalendarAccess
    let palette: KitPalette
    let request: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DashLabel(icon: "calendar", title: "Up next", palette: palette)
            switch access {
            case .unknown:
                VStack(spacing: 8) {
                    DashNote(text: "kshell needs to see your calendars", palette: palette)
                    Button(action: request) {
                        Text("Allow calendar access")
                            .font(.custom(palette.font, size: 11).weight(.bold))
                            .foregroundColor(.black.opacity(0.85))
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(dashShape(palette, radius: 8).fill(palette.accent))
                    }
                    .buttonStyle(.plain)
                    .pressBounce()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .denied:
                DashNote(text: "Calendar access is off — System Settings › Privacy › Calendars", palette: palette)
            case .granted where events.isEmpty:
                DashNote(text: "Nothing today or tomorrow", palette: palette)
            case .granted:
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(events.prefix(5).enumerated()), id: \.element.id) { index, event in
                        row(event, showDay: index == 0 || !sameDay(events[index - 1].start, event.start))
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func sameDay(_ a: Date, _ b: Date) -> Bool { Calendar.autoupdatingCurrent.isDate(a, inSameDayAs: b) }

    private func row(_ event: DashboardData.Event, showDay: Bool) -> some View {
        let now = Date()
        let live = !event.allDay && event.start <= now && event.end > now
        let colour = event.colour.map { Color(cgColor: $0) } ?? palette.accent
        return HStack(spacing: 9) {
            Text(showDay ? dayName(event.start) : "")
                .font(.custom(palette.font, size: 9.5).weight(.bold))
                .foregroundColor(palette.highlight.opacity(0.7))
                .frame(width: 54, alignment: .leading)
            Capsule().fill(colour).frame(width: 3, height: 26)
                .shadow(color: live ? colour : .clear, radius: 4)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.custom(palette.font, size: 12).weight(live ? .bold : .regular))
                    .foregroundColor(palette.foreground)
                    .lineLimit(1)
                Text(timeText(event, live: live))
                    .font(.custom(palette.font, size: 10).monospacedDigit())
                    .foregroundColor(live ? palette.accent : palette.dim)
            }
            Spacer(minLength: 0)
        }
    }

    private func dayName(_ date: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        if calendar.isDateInToday(date) { return "TODAY" }
        if calendar.isDateInTomorrow(date) { return "TOMORROW" }
        return date.formatted(.dateTime.weekday(.abbreviated)).uppercased()
    }

    private func timeText(_ event: DashboardData.Event, live: Bool) -> String {
        if event.allDay { return "all day" }
        let range = "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))"
        if live {
            let left = Int(event.end.timeIntervalSinceNow / 60)
            return "now · \(left) min left"
        }
        let until = event.start.timeIntervalSinceNow
        if until < 3600 { return "in \(max(1, Int(until / 60))) min · \(range)" }
        return range
    }
}

// MARK: - now playing

private struct DashNowPlaying: View {
    let state: MediaState
    let palette: KitPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DashLabel(icon: "waveform", title: "Now playing", palette: palette) {
                if state.hasTrack {
                    StatusPill(text: state.isPlaying ? "playing" : "paused", lit: state.isPlaying, palette: palette)
                }
            }
            if state.hasTrack {
                HStack(spacing: 12) {
                    artwork
                    VStack(alignment: .leading, spacing: 3) {
                        Text(state.title)
                            .font(.custom(palette.font, size: 13).weight(.bold))
                            .foregroundColor(palette.foreground)
                            .lineLimit(2)
                        Text(state.artist)
                            .font(.custom(palette.font, size: 11))
                            .foregroundColor(palette.dim)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 8)
                DashMeter(value: state.progress, palette: palette, warn: 2)
                HStack(spacing: 18) {
                    Spacer()
                    control("backward.fill", .previous)
                    control(state.isPlaying ? "pause.fill" : "play.fill", .playPause, size: 17)
                    control("forward.fill", .next)
                    Spacer()
                }
                .padding(.top, 8)
            } else {
                DashNote(text: "Nothing playing", palette: palette)
            }
        }
    }

    @ViewBuilder private var artwork: some View {
        let shape = dashShape(palette, radius: 10)
        if let path = state.artworkPath, let image = NSImage(contentsOfFile: path) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                .frame(width: 58, height: 58).clipShape(shape)
                .shadow(color: palette.accent.opacity(0.45), radius: 8)
        } else {
            shape.fill(palette.accent.opacity(0.15))
                .frame(width: 58, height: 58)
                .overlay(Image(systemName: "music.note").foregroundColor(palette.accent))
        }
    }

    private func control(_ symbol: String, _ action: MediaControl, size: CGFloat = 13) -> some View {
        Button { MediaMonitor.shared.control(action) } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .bold))
                .foregroundColor(palette.foreground.opacity(0.9))
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pressBounce()
    }
}

// MARK: - repositories

private struct DashRepos: View {
    let repos: [DashboardData.Repo]
    let palette: KitPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DashLabel(icon: "arrow.triangle.branch", title: "Repositories", palette: palette) {
                let busy = repos.filter { !$0.clean }.count
                if !repos.isEmpty {
                    StatusPill(text: busy == 0 ? "all clean" : "\(busy) to tidy", lit: busy > 0, palette: palette)
                }
            }
            if repos.isEmpty {
                DashNote(text: "Looking for repositories…", palette: palette)
            } else {
                VStack(spacing: 5) {
                    ForEach(repos.prefix(5)) { row($0) }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func row(_ repo: DashboardData.Repo) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(repo.clean ? palette.dim.opacity(0.4) : palette.accent)
                .frame(width: 6, height: 6)
                .shadow(color: repo.clean ? .clear : palette.accent, radius: 3)
            Text(repo.name)
                .font(.custom(palette.font, size: 12).weight(.bold))
                .foregroundColor(palette.foreground)
                .frame(width: 92, alignment: .leading)
                .lineLimit(1)
            Text(repo.branch)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(palette.highlight.opacity(0.8))
                .frame(width: 70, alignment: .leading)
                .lineLimit(1)
            Text(repo.subject)
                .font(.custom(palette.font, size: 11))
                .foregroundColor(palette.dim)
                .lineLimit(1)
            Spacer(minLength: 4)
            if repo.changes > 0 { badge("pencil", "\(repo.changes)") }
            if repo.ahead > 0 { badge("arrow.up", "\(repo.ahead)") }
            if repo.behind > 0 { badge("arrow.down", "\(repo.behind)") }
            if let last = repo.lastCommit {
                Text(last, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .font(.custom(palette.font, size: 10).monospacedDigit())
                    .foregroundColor(palette.dim.opacity(0.8))
                    .frame(width: 62, alignment: .trailing)
            }
        }
    }

    private func badge(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: icon).font(.system(size: 8, weight: .bold))
            Text(text).font(.system(size: 10, weight: .bold).monospacedDigit())
        }
        .foregroundColor(palette.accent)
    }
}

// MARK: - devices and the Mac

private struct DashDevices: View {
    let devices: [DashboardData.Device]
    let system: DashboardData.System
    let palette: KitPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DashLabel(icon: "battery.75percent", title: "Devices", palette: palette)
            VStack(spacing: 6) {
                ForEach(devices.prefix(4)) { device in
                    HStack(spacing: 8) {
                        Image(systemName: icon(device.kind))
                            .font(.system(size: 11))
                            .foregroundColor(palette.accent)
                            .frame(width: 16)
                        Text(device.name)
                            .font(.custom(palette.font, size: 11.5))
                            .foregroundColor(palette.foreground)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let level = device.battery {
                            if device.charging {
                                Image(systemName: "bolt.fill").font(.system(size: 8)).foregroundColor(palette.accent)
                            }
                            DashMeter(value: Double(level) / 100, palette: palette, warn: 2)
                                .frame(width: 44)
                            Text("\(level)%")
                                .font(.custom(palette.font, size: 10.5).monospacedDigit())
                                .foregroundColor(level <= 20 && !device.charging ? .orange : palette.dim)
                                .frame(width: 32, alignment: .trailing)
                        }
                    }
                }
            }
            Spacer(minLength: 8)
            HStack(spacing: 10) {
                gauge("CPU", system.cpu)
                gauge("RAM", system.memory)
                gauge("DISK", system.diskTotal > 0 ? 1 - Double(system.diskFree) / Double(system.diskTotal) : 0)
            }
            Text("up \(uptime) · \(ByteCountFormatter.string(fromByteCount: system.diskFree, countStyle: .file)) free")
                .font(.custom(palette.font, size: 9.5))
                .foregroundColor(palette.dim.opacity(0.8))
                .padding(.top, 5)
        }
    }

    private var uptime: String {
        let hours = Int(system.uptime / 3600)
        return hours >= 24 ? "\(hours / 24)d \(hours % 24)h" : "\(hours)h \(Int(system.uptime / 60) % 60)m"
    }

    private func gauge(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label).font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                    .foregroundColor(palette.highlight.opacity(0.8))
                Spacer()
                Text("\(Int(value * 100))%").font(.system(size: 9, design: .monospaced))
                    .foregroundColor(palette.dim)
            }
            DashMeter(value: value, palette: palette)
        }
    }

    private func icon(_ kind: DashboardData.Device.Kind) -> String {
        switch kind {
        case .mac: return "laptopcomputer"
        case .phone: return "iphone"
        case .watch: return "applewatch"
        case .headphones: return "airpodspro"
        case .gamepad: return "gamecontroller.fill"
        case .mouse: return "computermouse.fill"
        case .keyboard: return "keyboard.fill"
        case .other: return "dot.radiowaves.left.and.right"
        }
    }
}
