import AppKit
import EventKit
import SwiftUI

/// The calendar: a centred menu with the month big on the left — today lit,
/// a dot under every day with something on — and on the right a big clock
/// with the day's progress and the armed day's events. Opened by clicking
/// the clock (or `kshell trigger calendar_toggle`); the arrows walk the days,
/// h/l or [ ] step through months, t comes back to today.
final class CalendarPanel {
    private let overlay: OverlayLauncher
    private let agenda = CalendarAgenda()

    init(viewModel: BarViewModel, margin: CGFloat) {
        let agenda = self.agenda
        overlay = OverlayLauncher(
            viewModel: viewModel,
            centered: true,
            size: MenuSize.large,
            content: { onClose in
                AnyView(CalendarView(viewModel: viewModel, agenda: agenda, onClose: onClose))
            }
        )
    }

    func toggle() { overlay.toggle() }
    func show() { overlay.show() }
    func hide() { overlay.hide() }
}

/// The events of the weeks on show, by day. Read only when calendar access
/// has already been given (the dashboard asks for it).
final class CalendarAgenda: ObservableObject {
    struct Event: Identifiable, Equatable {
        var id: String
        var title: String
        var start: Date
        var end: Date
        var allDay: Bool
        var colour: CGColor?
        var calendar: String
    }

    @Published private(set) var byDay: [Date: [Event]] = [:]
    @Published private(set) var access = true
    private let store = EKEventStore()
    private let queue = DispatchQueue(label: "kshell.calendar-agenda", qos: .userInitiated)
    private var loaded: DateInterval?

    func load(_ interval: DateInterval) {
        guard interval != loaded else { return }
        loaded = interval
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            access = false
            return
        }
        access = true
        let store = store
        queue.async { [weak self] in
            let calendar = Calendar.autoupdatingCurrent
            let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
            var days: [Date: [Event]] = [:]
            for event in store.events(matching: predicate) {
                let item = Event(id: (event.eventIdentifier ?? UUID().uuidString) + "\(event.startDate.timeIntervalSince1970)",
                                 title: event.title ?? "", start: event.startDate, end: event.endDate,
                                 allDay: event.isAllDay, colour: event.calendar?.cgColor,
                                 calendar: event.calendar?.title ?? "")
                // an event over several days shows on each of them
                var day = calendar.startOfDay(for: max(event.startDate, interval.start))
                let last = min(event.endDate.addingTimeInterval(-1), interval.end)
                while day <= last {
                    days[day, default: []].append(item)
                    guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                    day = next
                }
            }
            for key in days.keys {
                days[key]?.sort { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
            }
            DispatchQueue.main.async { self?.byDay = days }
        }
    }
}

struct CalendarView: View {
    @ObservedObject var viewModel: BarViewModel
    @ObservedObject var agenda: CalendarAgenda
    let onClose: () -> Void

    /// The armed day.
    @State private var day = Calendar.autoupdatingCurrent.startOfDay(for: Date())
    @State private var direction: Edge = .trailing
    @FocusState private var focused: Bool

    private var bar: BarConfig { viewModel.appearance }
    private var palette: KitPalette { KitPalette(theme: viewModel.theme, bar: bar) }
    private var calendar: Calendar { .autoupdatingCurrent }

    private var month: Date {
        calendar.dateInterval(of: .month, for: day)?.start ?? day
    }

    var body: some View {
        VStack(spacing: 0) {
            KitHeader(icon: "calendar", title: month.formatted(.dateTime.month(.wide).year()),
                      subtitle: subtitle, palette: palette) {
                HStack(spacing: 6) {
                    arrow("chevron.left") { _ = stepMonth(-1) }
                    arrow("chevron.right") { _ = stepMonth(1) }
                }
            }
            GeometryReader { geo in
                HStack(alignment: .top, spacing: 0) {
                    grid
                        .id(month)
                        .transition(.asymmetric(
                            insertion: .move(edge: direction).combined(with: .opacity),
                            removal: .opacity
                        ))
                        .padding(.leading, 18)
                        .padding(.trailing, 10)
                        .padding(.top, 8)
                        .frame(width: geo.size.width * 0.6, alignment: .top)
                    side
                        .padding(.trailing, 18)
                        .padding(.leading, 8)
                        .padding(.top, 8)
                        .frame(width: geo.size.width * 0.4)
                }
            }
            KitFooter(hints: [("←→↑↓", "day"), ("[ ]", "month"), ("t", "today"), ("esc", "close")],
                      palette: palette) { EmptyView() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(PanelSurface(viewModel: viewModel, edge: .top, fallback: SheetShape(radius: 22)))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.leftArrow) { stepDay(-1) }
        .onKeyPress(.rightArrow) { stepDay(1) }
        .onKeyPress(.upArrow) { stepDay(-7) }
        .onKeyPress(.downArrow) { stepDay(7) }
        .onKeyPress("h", phases: .held) { _ in stepMonth(-1) }
        .onKeyPress("l", phases: .held) { _ in stepMonth(1) }
        .onKeyPress("[", phases: .held) { _ in stepMonth(-1) }
        .onKeyPress("]", phases: .held) { _ in stepMonth(1) }
        .onKeyPressOnce("t") {
            let today = calendar.startOfDay(for: Date())
            direction = today < day ? .leading : .trailing
            withAnimation(.kLayout) { day = today }
            return .handled
        }
        .onKeyPress(.escape) { onClose(); return .handled }
        .onExitCommand { onClose() }
        .onAppear {
            focused = true
            loadAgenda()
        }
        .onChange(of: month) { _, _ in loadAgenda() }
        .onPanelKey {
            focused = true
        }
    }

    private var subtitle: String {
        let today = Date()
        let week = calendar.component(.weekOfYear, from: today)
        let number = calendar.ordinality(of: .day, in: .year, for: today) ?? 0
        return "\(today.formatted(.dateTime.weekday(.wide).day().month(.wide))) · week \(week) · day \(number)"
    }

    private func loadAgenda() {
        guard let first = days.first, let last = days.last,
              let end = calendar.date(byAdding: .day, value: 1, to: last) else { return }
        agenda.load(DateInterval(start: first, end: end))
    }

    private func stepDay(_ by: Int) -> KeyPress.Result {
        guard let next = calendar.date(byAdding: .day, value: by, to: day) else { return .handled }
        if !calendar.isDate(next, equalTo: day, toGranularity: .month) {
            direction = by > 0 ? .trailing : .leading
        }
        withAnimation(.kSelect) { day = next }
        return .handled
    }

    private func stepMonth(_ by: Int) -> KeyPress.Result {
        direction = by > 0 ? .trailing : .leading
        guard let next = calendar.date(byAdding: .month, value: by, to: day) else { return .handled }
        withAnimation(.kLayout) { day = calendar.startOfDay(for: next) }
        return .handled
    }

    private func arrow(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(palette.foreground.opacity(0.8))
                .frame(width: 24, height: 24)
                .background(dayShape.fill(palette.foreground.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .pressBounce()
    }

    // MARK: - the month

    /// The days to show: whole weeks, from the week the month starts in.
    private var days: [Date] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let first = interval.start
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let start = calendar.date(byAdding: .day, value: -lead, to: first) ?? first
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let weeks = Int(ceil(Double(lead + count) / 7))
        return (0..<(weeks * 7)).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private var weekdays: [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private var dayShape: AnyShape {
        if palette.neon { return AnyShape(SlantShape(slant: 5)) }
        if palette.hud { return AnyShape(ChamferShape(cut: 5)) }
        if palette.forge { return AnyShape(StepShape(step: 5)) }
        if palette.frost { return AnyShape(FacetShape(facet: 7)) }
        if palette.phosphor { return AnyShape(Rectangle()) }
        if palette.tempest { return AnyShape(RoundedRectangle(cornerRadius: 4)) }
        return AnyShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(weekdays.indices, id: \.self) { index in
                Text(palette.neon || palette.hud ? weekdays[index].uppercased() : weekdays[index])
                    .font(.custom(bar.fontFamily, size: 11).weight(.bold))
                    .foregroundColor(palette.highlight.opacity(0.75))
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 4)
            }
            // Keyed by the date: the weekday names above use 0…6, and a grid
            // drops views whose ids repeat.
            ForEach(Array(days.enumerated()), id: \.element) { index, date in
                cell(date)
                    .onTapGesture { withAnimation(.kSelect) { day = date } }
                    .cascade(index / 7, from: direction)
            }
        }
    }

    private func cell(_ date: Date) -> some View {
        let inMonth = calendar.isDate(date, equalTo: month, toGranularity: .month)
        let today = calendar.isDateInToday(date)
        let armed = calendar.isDate(date, inSameDayAs: day)
        let weekend = calendar.isDateInWeekend(date)
        let events = agenda.byDay[calendar.startOfDay(for: date)] ?? []
        return VStack(spacing: 4) {
            Text("\(calendar.component(.day, from: date))")
                .font(.custom(bar.fontFamily, size: 15).weight(today ? .black : .regular))
                .foregroundColor(today ? .black.opacity(0.85)
                                 : palette.foreground.opacity(inMonth ? (weekend ? 0.6 : 0.92) : 0.25))
            HStack(spacing: 3) {
                ForEach(Array(events.prefix(3).enumerated()), id: \.offset) { _, event in
                    Circle()
                        .fill(today ? Color.black.opacity(0.7) : (event.colour.map { Color(cgColor: $0) } ?? palette.accent))
                        .frame(width: 4.5, height: 4.5)
                }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background {
            ZStack {
                if today {
                    dayShape.fill(palette.accent)
                        .shadow(color: palette.accent.opacity(0.8), radius: 6)
                        .overlay {
                            if palette.neon {
                                dayShape.stroke(palette.highlight, lineWidth: 1.1).offset(x: 2, y: -1.5)
                            }
                        }
                } else if inMonth {
                    dayShape.fill(palette.foreground.opacity(0.035))
                }
                if armed {
                    dayShape.stroke(today ? palette.highlight : palette.accent, lineWidth: 1.6)
                        .shadow(color: palette.accent.opacity(0.7), radius: 5)
                }
            }
        }
        .contentShape(Rectangle())
    }

    // MARK: - the side

    private var side: some View {
        VStack(alignment: .leading, spacing: 16) {
            CalendarClock(palette: palette)
            VStack(alignment: .leading, spacing: 3) {
                Text(calendar.isDateInToday(day) ? "Today" : day.formatted(.dateTime.weekday(.wide)))
                    .font(.custom(bar.fontFamily, size: 17))
                    .foregroundColor(palette.foreground)
                Text(day.formatted(.dateTime.day().month(.wide).year()))
                    .font(.custom(bar.fontFamily, size: 11))
                    .foregroundColor(palette.dim)
            }
            .id(day)
            .transition(.blurSwap)
            events
            Spacer(minLength: 0)
        }
        .animation(.kLayout, value: day)
    }

    @ViewBuilder
    private var events: some View {
        let list = agenda.byDay[day] ?? []
        if !agenda.access {
            Text("No calendar access — open the dashboard (alt-d) once to grant it.")
                .font(.custom(bar.fontFamily, size: 11))
                .foregroundColor(palette.dim)
        } else if list.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                Text("Nothing on")
            }
            .font(.custom(bar.fontFamily, size: 12))
            .foregroundColor(palette.dim)
            .padding(.top, 4)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { index, event in
                        HStack(alignment: .top, spacing: 10) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(event.colour.map { Color(cgColor: $0) } ?? palette.accent)
                                .frame(width: 3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title)
                                    .font(.custom(bar.fontFamily, size: 12.5))
                                    .foregroundColor(palette.foreground)
                                    .lineLimit(2)
                                Text(event.allDay ? "All day · \(event.calendar)"
                                     : "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened)) · \(event.calendar)")
                                    .font(.custom(bar.fontFamily, size: 10.5))
                                    .foregroundColor(palette.dim)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.foreground.opacity(0.05)))
                        .cascade(index)
                    }
                }
            }
        }
    }
}

/// A big clock with seconds and a line under it filling as the day goes.
private struct CalendarClock: View {
    let palette: KitPalette

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let start = Calendar.autoupdatingCurrent.startOfDay(for: now)
            let progress = now.timeIntervalSince(start) / 86_400
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    let time = now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                    if palette.neon {
                        ChromaText(text: time, font: .system(size: 40, weight: .black).italic().monospacedDigit(),
                                   magenta: palette.accent, cyan: palette.highlight, foreground: palette.foreground)
                    } else {
                        Text(time)
                            .font(.system(size: 40, weight: .bold).monospacedDigit())
                            .foregroundColor(palette.foreground)
                    }
                    Text(now.formatted(.dateTime.second(.twoDigits)))
                        .font(.system(size: 16, weight: .bold).monospacedDigit())
                        .foregroundColor(palette.highlight)
                        .contentTransition(.numericText())
                    Spacer()
                    Text("\(Int(progress * 100))% of today")
                        .font(.custom(palette.font, size: 10.5))
                        .foregroundColor(palette.dim)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.foreground.opacity(0.1))
                        Capsule()
                            .fill(LinearGradient(colors: [palette.accent, palette.highlight],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * progress)
                            .shadow(color: palette.accent.opacity(0.7), radius: 4)
                    }
                }
                .frame(height: 4)
            }
        }
    }
}
