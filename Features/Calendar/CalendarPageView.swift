import SwiftUI

struct DayHeader: View {
    let day: Date

    var body: some View {
        let today = Swedish.calendar.isDateInToday(day)
        VStack(spacing: 3) {
            Text(verbatim: Swedish.string(day, .dateTime.weekday(.abbreviated)).capitalized)
                .font(.app(11, today ? .bold : .regular))
                .foregroundStyle(today ? Paint.ink : .muted)
            Text(verbatim: Swedish.string(day, .dateTime.day()))
                .font(.app(14, today ? .bold : .regular))
                .padding(.horizontal, 12).padding(.vertical, 2)
                .foregroundStyle(today ? Paint.onAccent : .muted)
                .background(today ? Paint.accent : .clear, in: Capsule())
        }
    }
}

/// Demo events are styled by their source. Real ones have the colour of their calendar.
struct EventStyle {
    let fill: AnyShapeStyle
    let text: AnyShapeStyle
    let name: LocalizedStringKey

    static func of(_ source: EventSource) -> EventStyle {
        switch source {
        case .timeEdit: EventStyle(fill: AnyShapeStyle(Paint.inset), text: AnyShapeStyle(Paint.ink), name: "TimeEdit")
        case .appleCalendar: EventStyle(fill: AnyShapeStyle(Paint.strong), text: AnyShapeStyle(Paint.onStrong), name: "Apple Kalender")
        case .feed: EventStyle(fill: AnyShapeStyle(Paint.accent), text: AnyShapeStyle(Paint.onAccent), name: "Inlämning")
        }
    }

    static func of(_ event: EventItem) -> EventStyle {
        guard let color = event.color else { return of(event.source) }
        return EventStyle(fill: AnyShapeStyle(CalendarColor.Fill(color: color)),
                          text: AnyShapeStyle(CalendarColor.Text(color: color)), name: "Apple Kalender")
    }
}

/// The colour of a calendar. The ring shows it also where the colour is close to what is behind it.
struct EventDot: View {
    let fill: AnyShapeStyle
    let size: CGFloat

    var body: some View {
        Circle().fill(fill).overlay(Circle().strokeBorder(Paint.ink.opacity(0.6)))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct EventBlock: View {
    let event: EventItem
    var compact = false
    /// Too low for two lines.
    var short = false
    /// Lines for the title in a compact block.
    var lines = 1
    @Environment(AppState.self) private var state

    var body: some View {
        let style = EventStyle.of(event)
        VStack(alignment: .leading, spacing: 1) {
            Text(event.title).font(.app(compact || short ? 11 : 12, .semibold)).lineLimit(short ? 1 : compact ? lines : 2)
            if !short {
                Text(verbatim: compact ? event.startText : "\(event.timeText) · \(event.location)")
                    .font(.app(10)).opacity(0.7).lineLimit(1)
            }
        }
        .padding(.horizontal, compact || short ? 7 : 10)
        .padding(.vertical, short ? 1 : compact ? 5 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(style.fill, in: RoundedRectangle(cornerRadius: compact || short ? 8 : 15, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: compact || short ? 8 : 15, style: .continuous))
        .foregroundStyle(style.text)
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
        .opacity(state.isHandedIn(event) ? 0.45 : 1)
        .accessibilityElement(children: .combine)
        .opensDetails(of: event)
    }
}

struct CalendarPageView: View {
    @Environment(AppState.self) private var state
    @State private var offset = 0
    @State private var direction = 1
    @Environment(\.motionDisabled) private var motionDisabled

    private func turn(_ step: Int) {
        guard step != 0 else { return }
        direction = step
        // On the next turn of the loop, so that the week that leaves also knows which way.
        Task { @MainActor in
            withAnimation(motionDisabled ? nil : .smooth(duration: 0.35)) { offset += step }
        }
    }

    var body: some View {
        let anchor = Swedish.calendar.date(byAdding: .weekOfYear, value: offset, to: .now)!
        let week = Swedish.week(of: anchor)
        let count = week.reduce(0) { $0 + state.events(on: $1).count }
        let hours = DayLayout.hours(for: week.flatMap { DayLayout.slots(state.events(on: $0), on: $0) })
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Schema & deadlines"), subtitle: Text("Händelser den här veckan: \(count)")) {
                // To the left of the arrows, so that they stay put when it appears.
                if offset != 0 { PillButton(title: "Denna vecka", style: .dark) { turn(-offset) } }
                CircleButton(icon: "chevron.left", label: "Förra veckan", size: 38) { turn(-1) }
                CircleButton(icon: "chevron.right", label: "Nästa vecka", size: 38) { turn(1) }
            }
            HStack(alignment: .top, spacing: 18) {
                Card(padding: 20) {
                    // The old and the new week lie on top of each other and are cut at the card.
                    ZStack { grid(week, hours).id(offset).transition(.week(direction)) }.clipped()
                }
                .swipesWeeks(turn).entrance(0)
                upNext.frame(width: 340).entrance(1)
            }
        }
        .task(id: offset) { await state.refreshCalendar(around: anchor) }
    }

    private func grid(_ week: [Date], _ hours: Range<Int>) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text(verbatim: Swedish.months(of: week))
                    .font(.app(12, .medium))
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .foregroundStyle(Paint.onAccent)
                    .background(Paint.accent, in: Capsule())
                Spacer()
                Text("Vecka \(Swedish.calendar.component(.weekOfYear, from: week[0]))").font(.app(15, .semibold))
                Spacer()
                legend
            }
            HStack(spacing: 6) {
                Color.clear.frame(width: 44, height: 1)
                ForEach(week, id: \.self) { DayHeader(day: $0).frame(maxWidth: .infinity) }
            }
            if week.contains(where: { day in state.events(on: day).contains(where: \.inAllDayRow) }) {
                HStack(alignment: .top, spacing: 6) {
                    Text("Heldag").font(.app(10)).foregroundStyle(Paint.muted).frame(width: 44, alignment: .leading)
                    ForEach(week, id: \.self) { day in
                        VStack(spacing: 3) {
                            ForEach(state.events(on: day).filter(\.inAllDayRow)) { event in
                                let style = EventStyle.of(event)
                                Text(event.title).font(.app(11, .semibold)).lineLimit(1)
                                    .padding(.horizontal, 7).padding(.vertical, 3)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(style.fill, in: RoundedRectangle(cornerRadius: 9))
                                    .foregroundStyle(style.text)
                                    .opacity(state.isHandedIn(event) ? 0.45 : 1)
                                    .opensDetails(of: event)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            if let fixed = state.calendarHeight.hourHeight {
                hourGrid(week, hours, fixed)
            } else {
                GeometryReader { geo in hourGrid(week, hours, geo.size.height / CGFloat(hours.count)) }
            }
        }
    }

    private func hourGrid(_ week: [Date], _ hours: Range<Int>, _ height: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(spacing: 0) {
                ForEach(hours, id: \.self) { hour in
                    // Every other hour is labelled when the rows get low.
                    Text(verbatim: height >= 24 || hour % 2 == 0 ? String(format: "%02d:00", hour) : "")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                        .frame(width: 44, height: height, alignment: .topLeading)
                }
            }
            ForEach(week, id: \.self) { column($0, hours, height) }
        }
    }

    /// The student's own calendars once connected.
    @ViewBuilder private var legend: some View {
        if state.usesRealCalendar {
            ForEach(state.calendars.filter { state.role(of: $0) != .hidden }.prefix(5)) { calendar in
                HStack(spacing: 5) {
                    EventDot(fill: AnyShapeStyle(CalendarColor.Fill(color: state.color(of: calendar))), size: 11)
                    Text(verbatim: calendar.title).font(.app(11)).lineLimit(1)
                }
            }
        } else if !state.isLive {
            ForEach(EventSource.allCases, id: \.self) { source in
                let style = EventStyle.of(source)
                HStack(spacing: 5) {
                    EventDot(fill: style.fill, size: 11)
                    Text(style.name).font(.app(11))
                }
            }
        }
    }

    private func y(_ hour: Double, _ hours: Range<Int>, _ height: CGFloat) -> CGFloat {
        CGFloat(min(max(hour - Double(hours.lowerBound), 0), Double(hours.count))) * height
    }

    private func column(_ day: Date, _ hours: Range<Int>, _ height: CGFloat) -> some View {
        let today = Swedish.calendar.isDateInToday(day)
        // The end of last night's event can fall before the first hour shown.
        let slots = DayLayout.slots(state.events(on: day), on: day)
            .filter { $0.to > Double(hours.lowerBound) && $0.from < Double(hours.upperBound) }
        return ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ForEach(hours, id: \.self) { _ in
                    VStack(spacing: 0) { Divider().opacity(0.5); Spacer(minLength: 0) }.frame(height: height)
                }
            }
            GeometryReader { geo in
                ForEach(slots) { slot in
                    let width = geo.size.width / CGFloat(slot.columns)
                    // As high as `slots` assumes at the least.
                    let tall = max(height * 0.75 - 1, y(slot.to, hours, height) - y(slot.from, hours, height) - 3)
                    EventBlock(event: slot.event, compact: slot.columns > 1, short: tall < 38)
                        .frame(width: max(0, width - 1), height: tall)
                        .offset(x: width * CGFloat(slot.column), y: y(slot.from, hours, height))
                }
            }
            if today {
                TimelineView(.everyMinute) { context in
                    let now = DayLayout.hour(context.date)
                    HStack(spacing: 0) {
                        Circle().fill(Color.nowLine).frame(width: 9, height: 9)
                        Rectangle().fill(Color.nowLine).frame(height: 1.5)
                    }
                    .offset(y: y(now, hours, height) - 4.5)
                    .opacity(now >= Double(hours.lowerBound) && now <= Double(hours.upperBound) ? 1 : 0)
                }
                .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: CGFloat(hours.count) * height)
        .background(today ? Paint.accent.opacity(0.14) : .clear)
    }

    private var upNext: some View {
        let next = state.events.filter { $0.end > .now && !state.isHandedIn($0) }.sorted { $0.start < $1.start }.prefix(5)
        return Card(padding: 18) {
            VStack(spacing: 10) {
                HStack {
                    Text("Härnäst").font(.app(20, .medium))
                    Spacer()
                    Text(next.count, format: .number).font(.app(12, .bold)).foregroundStyle(Paint.onStrong)
                        .padding(.horizontal, 11).padding(.vertical, 4).background(Paint.strong, in: Capsule())
                }
                ForEach(next) { event in
                    HStack(spacing: 14) {
                        VStack(alignment: .leading) {
                            Text(verbatim: Swedish.string(event.start, .dateTime.weekday(.abbreviated)).capitalized).font(.app(13, .semibold))
                            Text(verbatim: event.startText).font(.app(11)).foregroundStyle(Paint.muted)
                        }
                        .frame(width: 46, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).font(.app(13, .semibold)).lineLimit(1)
                            Text(event.location).font(.app(11)).foregroundStyle(Paint.muted).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        EventDot(fill: EventStyle.of(event).fill, size: 12)
                    }
                    .padding(12)
                    .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
                    .opensDetails(of: event)
                }
                if next.isEmpty { MascotEmpty(pose: .sleeping, text: "Inget mer den här veckan", size: 80) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension EventItem {
    var startText: String { allDay ? String(localized: "heldag") : Swedish.time(deadline ?? start) }
    var timeText: String {
        allDay ? String(localized: "heldag") : deadline.map(Swedish.time) ?? "\(Swedish.time(start))–\(Swedish.time(end))"
    }
}
