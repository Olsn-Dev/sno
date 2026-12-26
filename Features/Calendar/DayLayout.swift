import Foundation

/// Where the timed events of one day go in the week grid.
enum DayLayout {
    struct Slot: Identifiable {
        let event: EventItem
        /// Clipped to the day, in hours from midnight.
        let from: Double
        let to: Double
        /// The event goes on past this day's edge.
        var startsBefore = false
        var endsAfter = false
        var column = 0
        var columns = 1
        var id: String { event.id }
    }

    /// Wall clock hours, so that the clock change in March and October does not move anything.
    static func hour(_ date: Date) -> Double {
        let parts = Swedish.calendar.dateComponents([.hour, .minute], from: date)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
    }

    /// Events that overlap share the width.
    static func slots(_ events: [EventItem], on day: Date) -> [Slot] {
        let start = Swedish.calendar.startOfDay(for: day)
        let end = Swedish.calendar.date(byAdding: .day, value: 1, to: start)!
        var slots = events.filter { !$0.inAllDayRow }.map {
            Slot(event: $0, from: $0.start < start ? 0 : hour($0.start), to: $0.end >= end ? 24 : hour($0.end),
                 startsBefore: $0.start < start, endsAfter: $0.end > end)
        }
        .sorted { ($0.from, $0.to) < ($1.from, $1.to) }

        var group: [Int] = []
        var ends: [Double] = []
        func close() {
            for index in group { slots[index].columns = ends.count }
            group = []
            ends = []
        }
        for index in slots.indices {
            // Short events are drawn at least three quarters of an hour high.
            let to = max(slots[index].to, slots[index].from + 0.75)
            if let latest = ends.max(), slots[index].from >= latest { close() }
            if let free = ends.firstIndex(where: { $0 <= slots[index].from }) {
                ends[free] = to
                slots[index].column = free
            } else {
                slots[index].column = ends.count
                ends.append(to)
            }
            group.append(index)
        }
        close()
        return slots
    }

    /// 08–19, wider when something starts earlier or ends later. The midnight edge of an event
    /// that goes on into another day does not widen it.
    static func hours(for slots: [Slot]) -> Range<Int> {
        let first = min(8, slots.filter { !$0.startsBefore }.map { Int($0.from) }.min() ?? 8)
        let last = max(19, slots.filter { !$0.endsAfter }.map { Int($0.to.rounded(.up)) }.max() ?? 19)
        return first..<min(24, last)
    }
}

extension EventItem {
    /// Whole days, and anything that lasts a day or more, sit above the hours.
    var inAllDayRow: Bool { allDay || end.timeIntervalSince(start) >= 24 * 3600 }
}
