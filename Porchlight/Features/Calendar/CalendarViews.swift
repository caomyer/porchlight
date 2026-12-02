import SwiftUI

/// The Calendar destination: Week / Month / Day.
/// Other features add to it: `moments` (walks, feeds, meals) are drawn in the week and day
/// grids at their times, and `lanes` (chores, and month summaries of walks and meals) under
/// the grids and inside month cells.
struct CalendarScreen: View {
    var lanes: [CalendarLane]
    var moments: (DayKey) -> [TimelineItem] = { _ in [] }
    /// Told the first day on screen, so features can load older days as the calendar pages back.
    var onShowFrom: (DayKey) -> Void = { _ in }

    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    @State private var mode: CalendarMode = .initial
    /// Any date inside the visible week, month or day.
    @State private var anchor = CompanionClock.now()
    @State private var selected: CalendarEvent?
    /// The sheet adding an event, when this iPad has the home calendar and may write it.
    @State private var adding: PocketEventEditor.Start?

    private var calendar: Calendar { store.calendar }

    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    header(now: CompanionClock.at(context.date))
                    // "Sam's calendar, updated Tuesday": quietly, when a phone has gone quiet.
                    StaleCalendarLines(sources: store.staleSources, fontSize: 13.5)
                    // Without the home calendar here, adding is a phone's (docs/design/calendar-add-edit.md).
                    if case let .notHere(home) = store.home {
                        Text("To add an event, use a phone that has \(HomeCalendarLogic.name(home)).")
                            .font(.body(13.5, weight: 600))
                            .foregroundStyle(Theme.muted)
                            .accessibilityIdentifier("wall-add-from-phone")
                    }
                }
                content(now: CompanionClock.at(context.date))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .simultaneousGesture(swipe)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
        }
        .overlay {
            if let selected {
                WallSheet(width: 540, onClose: { withAnimation(.easeOut(duration: 0.2)) { self.selected = nil } }) {
                    EventDetail(event: selected, calendar: calendar)
                }
            }
        }
        .sheet(item: $adding) { start in
            PocketEventEditor(start: start)
                .environment(\.dynamicTypeSize, .xxLarge)
        }
        .holdsWallStill(adding != nil)
        .task(id: visibleInterval) {
            if let visibleInterval {
                store.show(visibleInterval)
                onShowFrom(DayKey(visibleInterval.start, calendar: calendar))
            }
        }
        #if DEBUG
        .onAppear {
            // `-calendarDate 2026-09-30` opens on that day, for screenshots.
            if let day = UserDefaults.standard.string(forKey: "calendarDate") {
                anchor = DayKey(rawValue: day).startDate(in: calendar)
            }
            // `-calendarShowEvent <title>` opens that event's sheet, for screenshots.
            if let title = UserDefaults.standard.string(forKey: "calendarShowEvent") {
                selected = store.events.first { $0.title == title }
            }
        }
        #endif
    }

    // MARK: Header

    private func header(now: Date) -> some View {
        HStack(alignment: .center, spacing: 14) {
            // Long dates ("Wednesday, November 18") switch to a short form before anything
            // in the header wraps; the legend is the first thing to go.
            ViewThatFits(in: .horizontal) {
                title(compact: false)
                title(compact: true)
            }
            .layoutPriority(1)
            HStack(spacing: 6) {
                ForEach(CalendarMode.allCases, id: \.self) { option in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { mode = option }
                    } label: {
                        ModeChip(title: option.title, isSelected: mode == option)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(mode == option ? .isSelected : [])
                }
            }
            .padding(.leading, 4)
            HStack(spacing: 6) {
                Button { step(-1) } label: { ModeChip(symbol: "chevron.left") }
                    .accessibilityLabel("Previous")
                Button { step(1) } label: { ModeChip(symbol: "chevron.right") }
                    .accessibilityLabel("Next")
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { anchor = now }
                } label: {
                    ModeChip(title: "Today", isSelected: false)
                }
                .disabled(isShowingToday(now))
                .opacity(isShowingToday(now) ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            if let home = store.home.calendar {
                Button { adding = .new(home) } label: {
                    Label("Add", systemImage: "plus")
                        .font(.body(15, weight: 800))
                        .foregroundStyle(Theme.surface)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wall-calendar-add")
            }
            Spacer(minLength: 8)
            ViewThatFits(in: .horizontal) {
                legend(withLanes: true)
                legend(withLanes: false)
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .frame(minHeight: 48)
        .foregroundStyle(Theme.ink)
    }

    /// The header title; `compact` abbreviates month and weekday names.
    private func title(compact: Bool) -> some View {
        Group {
            switch mode {
            case .week:
                Text(weekTitle(compact: compact))
            case .month:
                Text(EventText.format(anchor, calendar, compact ? "MMM" : "MMMM"))
                    + Text(" \(EventText.format(anchor, calendar, "y"))").foregroundColor(Theme.muted)
            case .day:
                Text(EventText.format(anchor, calendar, compact ? "EEE MMM d" : "EEEE MMMM d"))
            }
        }
        .font(.display(40))
        .lineLimit(1)
        .fixedSize()
    }

    private func weekTitle(compact: Bool) -> String {
        let days = calendar.weekDays(containing: anchor)
        guard let first = days.first, let last = days.last else { return "" }
        if calendar.isDate(first, equalTo: last, toGranularity: .month) {
            return "\(EventText.format(first, calendar, compact ? "MMM d" : "MMMM d")) - \(calendar.component(.day, from: last))"
        }
        return "\(EventText.monthDay(first, calendar)) - \(EventText.monthDay(last, calendar))"
    }

    private func legend(withLanes: Bool) -> some View {
        HStack(spacing: 14) {
            ForEach(model.people) { person in
                LegendItem(color: person.color.color, title: person.name)
            }
            LegendItem(color: Theme.everyone, title: "Everyone")
            if withLanes {
                ForEach(lanes(for: mode)) { lane in
                    HStack(spacing: 6) {
                        lane.label
                            .frame(maxWidth: 20, maxHeight: 18)
                        if !lane.title.isEmpty {
                            Text(lane.title)
                        }
                    }
                    .font(.body(13, weight: 600))
                }
            }
        }
        .fixedSize()
    }

    /// The lanes this mode shows.
    private func lanes(for mode: CalendarMode) -> [CalendarLane] {
        let style: CalendarLane.Style = switch mode {
        case .week: .week
        case .day: .day
        case .month: .month
        }
        return lanes.filter { $0.styles.contains(style) }
    }

    // MARK: Content

    @ViewBuilder
    private func content(now: Date) -> some View {
        let today = DayKey(now, calendar: calendar)
        switch mode {
        case .week:
            TimeGrid(
                days: calendar.weekDays(containing: anchor).map { DayKey($0, calendar: calendar) },
                today: today,
                now: now,
                // Free together first, right under the week it answers for.
                lanes: (store.hasCalendars ? [WallFreeTogether.lane(store: store, now: now, onPlan: plan)] : []) + lanes(for: .week),
                isDetailed: false,
                moments: moments,
                onSelect: select
            )
        case .day:
            TimeGrid(
                days: [DayKey(anchor, calendar: calendar)],
                today: today,
                now: now,
                lanes: lanes(for: .day),
                isDetailed: true,
                moments: moments,
                onSelect: select
            )
        case .month:
            MonthGrid(
                anchor: anchor,
                today: today,
                lanes: lanes(for: .month),
                onSelectDay: { day in
                    withAnimation(.easeInOut(duration: 0.2)) {
                        anchor = day.startDate(in: calendar)
                        mode = .day
                    }
                }
            )
        }
    }

    /// A free evening tapped: the add sheet from then, when this iPad has the home calendar.
    private var plan: ((Date) -> Void)? {
        guard let home = store.home.calendar else { return nil }
        return { start in adding = .new(home, at: start) }
    }

    private func select(_ event: CalendarEvent) {
        withAnimation(.easeOut(duration: 0.2)) { selected = event }
    }

    // MARK: Navigation

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 40)
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 80, abs(dx) > abs(value.translation.height) * 1.5 else { return }
                step(dx < 0 ? 1 : -1)
            }
    }

    private func step(_ direction: Int) {
        let component: Calendar.Component = switch mode {
        case .week: .weekOfYear
        case .month: .month
        case .day: .day
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            anchor = calendar.date(byAdding: component, value: direction, to: anchor) ?? anchor
        }
    }

    private func isShowingToday(_ now: Date) -> Bool {
        let granularity: Calendar.Component = switch mode {
        case .week: .weekOfYear
        case .month: .month
        case .day: .day
        }
        return calendar.isDate(anchor, equalTo: now, toGranularity: granularity)
    }

    /// What the current mode shows, so the store can load it.
    private var visibleInterval: DateInterval? {
        switch mode {
        case .week: calendar.dateInterval(of: .weekOfYear, for: anchor)
        case .day: calendar.dateInterval(of: .day, for: anchor)
        case .month:
            calendar.monthGridDays(containing: anchor).first.flatMap { first in
                calendar.date(byAdding: .day, value: 42, to: first).map { DateInterval(start: first, end: $0) }
            }
        }
    }
}

enum CalendarMode: String, CaseIterable {
    case week, month, day

    static var initial: CalendarMode {
        #if DEBUG
        // e.g. launch with `-calendarMode month` for screenshots
        if let name = UserDefaults.standard.string(forKey: "calendarMode"), let mode = CalendarMode(rawValue: name) {
            return mode
        }
        #endif
        return .week
    }

    var title: String {
        switch self {
        case .week: "Week"
        case .month: "Month"
        case .day: "Day"
        }
    }
}

/// The small rounded chip used in the calendar header.
private struct ModeChip: View {
    var title: String? = nil
    var symbol: String? = nil
    var isSelected = false

    var body: some View {
        Group {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 34)
            } else if let title {
                Text(title)
                    .font(.body(13, weight: 700))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 13)
            }
        }
        .frame(height: 34)
        .foregroundStyle(isSelected ? Theme.surface : Theme.ink)
        .background(isSelected ? Theme.ink : Theme.surface, in: Capsule())
        .overlay(Capsule().stroke(isSelected ? Theme.ink : Theme.line))
        .contentShape(Capsule())
    }
}

private struct LegendItem: View {
    let color: Color
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(title).font(.body(13, weight: 600))
        }
    }
}

// MARK: - Shared event pieces

/// The square on the left of a Today row: the event's emoji, or a soft dot.
struct EventMark: View {
    let event: CalendarEvent
    let color: Color

    var body: some View {
        Group {
            if let emoji = event.emoji {
                Text(emoji).font(.system(size: 22))
            } else {
                Image(systemName: event.isBusy ? "lock.fill" : "calendar")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 30, height: 30)
                    .background(color.wash(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
        .frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }
}

/// A person's avatar, or a heart for the whole household.
/// "James", "Mia" or "Everyone".
func ownerName(_ owner: Owner, people: [Person]) -> String {
    switch owner {
    case .everyone: "Everyone"
    case let .person(id): people.first { $0.id == id }?.name ?? "Everyone"
    }
}

/// The small sheet shown when an event is tapped, here or on Today.
struct EventDetail: View {
    let event: CalendarEvent
    let calendar: Calendar

    @Environment(CalendarStore.self) private var store

    var body: some View {
        let color = store.color(for: event.owner)
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 16) {
                Group {
                    if let emoji = event.emoji {
                        Text(emoji).font(.system(size: 32))
                    } else {
                        Image(systemName: event.isBusy ? "lock.fill" : (event.isQuiet ? "briefcase.fill" : "calendar"))
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(color)
                    }
                }
                .frame(width: 60, height: 60)
                .background(color.wash(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.display(28))
                        .lineLimit(2)
                    Text(when)
                        .font(.body(15, weight: 600))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.trailing, 40)
            }
            VStack(alignment: .leading, spacing: 12) {
                if let location = event.location {
                    row("mappin", location)
                }
                HStack(spacing: 12) {
                    OwnerFaces(owners: event.owners, people: store.people, size: 26)
                        .frame(minWidth: 22)
                    Text("\(event.owners.map { ownerName($0, people: store.people) }.joined(separator: " and ")) · \(source)")
                        .font(.body(15, weight: 600))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if event.isBusy {
                    row("eye.slash", "This calendar is shown as Busy only, so details stay private.")
                }
                if event.isQuiet, !event.quietEvents.isEmpty {
                    quietList
                }
                if let notes = event.notes {
                    Text(notes)
                        .font(.body(15))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(6)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.surface2.opacity(0.6), in: RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "From Sam's Google · Mia Soccer" for another device's event; "Work calendar" for this one's.
    private var source: String {
        event.from ?? (store.calendarName(event).isEmpty ? "calendar" : "\(store.calendarName(event)) calendar")
    }

    /// A quiet block's meetings, each with its time.
    private var quietList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(event.quietEvents.prefix(8).enumerated()), id: \.element.id) { index, item in
                if index > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(item.isAllDayLike ? "All day" : EventText.format(item.start, calendar, "jmm"))
                        .font(.body(14, weight: 700))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 76, alignment: .leading)
                    Text(item.title)
                        .font(.body(15, weight: 600))
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 9)
            }
            if event.quietEvents.count > 8 {
                Text("and \(event.quietEvents.count - 8) more")
                    .font(.body(13, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Theme.surface2.opacity(0.6), in: RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quiet-events")
    }

    private var when: String {
        let date = EventText.format(event.start, calendar, "EEEE MMMM d")
        if event.isQuiet, !event.isAllDay {
            return "\(date) · \(QuietWords.detail(event, calendar: calendar))"
        }
        if event.isAllDayLike {
            if let span = EventText.daySpan(event, calendar: calendar) { return "All day · \(span)" }
            return "\(date) · All day"
        }
        return "\(date) · \(EventText.timeRange(event, calendar: calendar, withPeriod: true))"
    }

    private func row(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(width: 22)
            Text(text).font(.body(15, weight: 600))
        }
    }
}

// MARK: - Today: Coming up

/// "Coming up" countdown card for Today: birthdays, anniversaries and holidays
/// in the next month. Hidden when there are none.
struct CountdownsCard: View {
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let countdowns = store.countdowns()
        if !countdowns.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Coming up").font(.display(22))
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(countdowns) { countdown in
                        CountdownRow(countdown: countdown, color: store.color(for: countdown.event.owner), calendar: store.calendar)
                    }
                }
            }
            .foregroundStyle(Theme.ink)
            .card()
        }
    }
}

private struct CountdownRow: View {
    let countdown: Countdown
    let color: Color
    let calendar: Calendar

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 1) {
                if countdown.daysUntil == 0 {
                    Text("Today")
                        .font(.display(15))
                } else {
                    Text("\(countdown.daysUntil)")
                        .font(.display(20))
                        .monospacedDigit()
                    Text(countdown.daysUntil == 1 ? "DAY" : "DAYS")
                        .font(.body(10, weight: 700))
                        .tracking(0.5)
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(width: 52, height: 52)
            .background(color.wash(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text([countdown.event.emoji, countdown.event.title].compactMap { $0 }.joined(separator: " "))
                    .font(.body(15, weight: 700))
                    .lineLimit(1)
                Text(detail)
                    .font(.body(13, weight: 600))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// "Thu Nov 12 · 6:00 · Lucia's"
    private var detail: String {
        let event = countdown.event
        var parts = [EventText.shortDate(event.start, calendar: calendar)]
        if !event.isAllDayLike { parts.append(EventText.format(event.start, calendar, "jmm")) }
        if let location = event.location { parts.append(location) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Settings and onboarding

/// Calendar section inside Settings.
struct CalendarSettingsSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CalendarSourcesPanel()
            Text("Porchlight adds or changes an event only when you do, in the calendar your household chooses.")
                .font(.body(13.5, weight: 600))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }
}

/// Onboarding step: connect calendars.
struct CalendarOnboardingStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingHeading(
                title: "Bring your calendars together",
                subtitle: "Porchlight reads every calendar this iPad already knows about. Assign each one to a person so it gets their color."
            )
            CalendarSourcesPanel()
            Text("Porchlight adds or changes an event only when you do, in the calendar your household chooses.")
                .font(.body(14, weight: 600))
                .foregroundStyle(Theme.muted)
        }
    }
}
