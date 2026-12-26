import SwiftUI

struct DayHeader: View {
    let day: Date
    @Environment(\.accent) private var accent

    var body: some View {
        let today = Swedish.calendar.isDateInToday(day)
        VStack(spacing: 3) {
            Text(verbatim: Swedish.string(day, .dateTime.weekday(.abbreviated)).capitalized)
                .font(.app(11, today ? .bold : .regular))
            Text(verbatim: Swedish.string(day, .dateTime.day()))
                .font(.app(14, today ? .bold : .regular))
                .padding(.horizontal, 12).padding(.vertical, 2)
                .background(today ? accent : .clear, in: Capsule())
        }
        .foregroundStyle(today ? Color.ink : .muted)
    }
}

/// Block style encodes the source: white = TimeEdit, dark = Apple Calendar, gold = Canvas.
struct EventStyle {
    let fill: Color
    let text: Color
    let name: LocalizedStringKey

    static func of(_ source: EventSource, accent: Color) -> EventStyle {
        switch source {
        case .timeEdit: EventStyle(fill: .white.opacity(0.82), text: .ink, name: "TimeEdit")
        case .appleCalendar: EventStyle(fill: .ink, text: .white, name: "Apple Kalender")
        case .canvas: EventStyle(fill: accent, text: .ink, name: "Canvas-deadline")
        }
    }
}

struct EventBlock: View {
    let event: EventItem
    var compact = false
    @Environment(\.accent) private var accent

    var body: some View {
        let style = EventStyle.of(event.source, accent: accent)
        VStack(alignment: .leading, spacing: 1) {
            Text(event.title).font(.app(compact ? 11 : 12, .semibold)).lineLimit(compact ? 1 : 2)
            Text(verbatim: compact ? Swedish.time(event.start) : "\(Swedish.time(event.start))–\(Swedish.time(event.end)) · \(event.location)")
                .font(.app(10)).opacity(0.7).lineLimit(1)
        }
        .padding(compact ? 7 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(style.fill, in: RoundedRectangle(cornerRadius: compact ? 11 : 15, style: .continuous))
        .foregroundStyle(style.text)
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
        .help("\(event.title)\n\(Swedish.time(event.start))–\(Swedish.time(event.end)) · \(event.location)")
        .accessibilityElement(children: .combine)
    }
}

struct CalendarPageView: View {
    private static let firstHour = 8
    private static let lastHour = 19
    private static let hourHeight: CGFloat = 58

    @Environment(AppState.self) private var state
    @Environment(\.accent) private var accent
    @State private var offset = 0

    var body: some View {
        let anchor = Swedish.calendar.date(byAdding: .weekOfYear, value: offset, to: .now)!
        let week = Swedish.week(of: anchor)
        let count = week.reduce(0) { $0 + state.events(on: $1).count }
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Schema & deadlines"), subtitle: Text("Händelser den här veckan: \(count)")) {
                CircleButton(icon: "chevron.left", label: "Förra veckan", size: 38) { offset -= 1 }
                PillButton(title: "Denna vecka", style: .dark) { offset = 0 }
                CircleButton(icon: "chevron.right", label: "Nästa vecka", size: 38) { offset += 1 }
            }
            HStack(alignment: .top, spacing: 18) {
                Card(padding: 20) { grid(week) }.entrance(0)
                upNext.frame(width: 340).entrance(1)
            }
        }
    }

    private func grid(_ week: [Date]) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text(verbatim: Swedish.string(week[0], .dateTime.month(.wide).year()).capitalized)
                    .font(.app(12, .medium))
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(accent, in: Capsule())
                Spacer()
                Text("Vecka \(Swedish.calendar.component(.weekOfYear, from: week[0]))").font(.app(15, .semibold))
                Spacer()
                ForEach(EventSource.allCases, id: \.self) { source in
                    let style = EventStyle.of(source, accent: accent)
                    HStack(spacing: 5) {
                        Circle().fill(style.fill).frame(width: 9, height: 9)
                        Text(style.name).font(.app(11))
                    }
                }
            }
            HStack(spacing: 6) {
                Color.clear.frame(width: 44, height: 1)
                ForEach(week, id: \.self) { DayHeader(day: $0).frame(maxWidth: .infinity) }
            }
            HStack(alignment: .top, spacing: 6) {
                VStack(spacing: 0) {
                    ForEach(Self.firstHour..<Self.lastHour, id: \.self) { hour in
                        Text(verbatim: String(format: "%02d:00", hour))
                            .font(.app(11)).foregroundStyle(Color.muted)
                            .frame(width: 44, height: Self.hourHeight, alignment: .topLeading)
                    }
                }
                ForEach(week, id: \.self, content: column)
            }
        }
    }

    /// Height of a time of day, measured from the first visible hour.
    private func y(_ date: Date) -> CGFloat {
        let parts = Swedish.calendar.dateComponents([.hour, .minute], from: date)
        let hours = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60 - Double(Self.firstHour)
        return CGFloat(min(max(hours, 0), Double(Self.lastHour - Self.firstHour))) * Self.hourHeight
    }

    private func column(_ day: Date) -> some View {
        let today = Swedish.calendar.isDateInToday(day)
        return ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ForEach(Self.firstHour..<Self.lastHour, id: \.self) { _ in
                    VStack { Divider().opacity(0.5); Spacer() }.frame(height: Self.hourHeight)
                }
            }
            ForEach(state.events(on: day)) { event in
                EventBlock(event: event)
                    .frame(height: max(36, y(event.end) - y(event.start) - 3))
                    .offset(y: y(event.start))
            }
            if today {
                TimelineView(.everyMinute) { context in
                    HStack(spacing: 0) {
                        Circle().fill(Color.nowLine).frame(width: 9, height: 9)
                        Rectangle().fill(Color.nowLine).frame(height: 1.5)
                    }
                    .offset(y: y(context.date) - 4.5)
                }
                .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity)
        .background(today ? accent.opacity(0.16) : .clear)
    }

    private var upNext: some View {
        let next = state.events.filter { $0.end > .now }.sorted { $0.start < $1.start }.prefix(5)
        return Card(padding: 18) {
            VStack(spacing: 10) {
                HStack {
                    Text("Härnäst").font(.app(20, .medium))
                    Spacer()
                    Text(next.count, format: .number).font(.app(12, .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 11).padding(.vertical, 4).background(Color.ink, in: Capsule())
                }
                ForEach(next) { event in
                    HStack(spacing: 14) {
                        VStack(alignment: .leading) {
                            Text(verbatim: Swedish.string(event.start, .dateTime.weekday(.abbreviated)).capitalized).font(.app(13, .semibold))
                            Text(verbatim: Swedish.time(event.start)).font(.app(11)).foregroundStyle(Color.muted)
                        }
                        .frame(width: 46, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).font(.app(13, .semibold)).lineLimit(1)
                            Text(event.location).font(.app(11)).foregroundStyle(Color.muted).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Circle().fill(EventStyle.of(event.source, accent: accent).fill).frame(width: 12, height: 12)
                    }
                    .padding(12)
                    .background(.white.opacity(0.32), in: RoundedRectangle(cornerRadius: 17))
                }
                if next.isEmpty { Text("Inget mer den här veckan").font(.app(13)).foregroundStyle(Color.muted) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
