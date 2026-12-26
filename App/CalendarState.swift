import SwiftUI

/// How tall the week view is drawn.
enum CalendarHeight: String, CaseIterable, Sendable {
    case fit, normal, large

    var name: LocalizedStringKey {
        switch self {
        case .fit: "Anpassa efter fönstret"
        case .normal: "Normal"
        case .large: "Stor"
        }
    }

    /// Nil when the hours share the height of the window.
    var hourHeight: CGFloat? {
        switch self {
        case .fit: nil
        case .normal: 58
        case .large: 80
        }
    }
}

/// How one calendar is used. Lesson hours are counted from the ones marked as schedule.
enum CalendarRole: String, CaseIterable, Sendable {
    case schedule, shown, hidden

    /// A first guess from the name, which the student can change.
    static func guess(for calendar: CalendarInfo) -> CalendarRole {
        let name = "\(calendar.title) \(calendar.account)".lowercased()
        if calendar.isBirthdays || ["helgdag", "holiday", "födelsedag", "birthday"].contains(where: name.contains) { return .hidden }
        return ["timeedit", "schema"].contains(where: name.contains) ? .schedule : .shown
    }
}

extension AppState {
    /// True when the events shown are the student's own.
    var usesRealCalendar: Bool { calendarConnected && calendarClient.access() == .allowed }

    /// A hidden lesson calendar is saved as this, so that showing it again still counts its hours.
    private static let hiddenSchedule = "hiddenSchedule"

    func role(of calendar: CalendarInfo) -> CalendarRole {
        guard let saved = calendarRoles[calendar.id] else { return .guess(for: calendar) }
        return saved == Self.hiddenSchedule ? .hidden : CalendarRole(rawValue: saved) ?? .guess(for: calendar)
    }

    func color(of calendar: CalendarInfo) -> CalendarColor {
        calendarColors[calendar.id].flatMap(CalendarColor.init) ?? (role(of: calendar) == .schedule ? .ice : .snow)
    }

    /// Picking a colour also shows a hidden calendar. Nil hides it.
    func setColor(_ color: CalendarColor?, of calendar: CalendarInfo) async {
        if let color {
            calendarColors[calendar.id] = color.rawValue
            if role(of: calendar) == .hidden {
                let guess = CalendarRole.guess(for: calendar)
                let lessons = calendarRoles[calendar.id] == Self.hiddenSchedule
                calendarRoles[calendar.id] = (lessons ? .schedule : guess == .hidden ? .shown : guess).rawValue
            }
        } else if role(of: calendar) != .hidden {
            calendarRoles[calendar.id] = role(of: calendar) == .schedule ? Self.hiddenSchedule : CalendarRole.hidden.rawValue
        }
        await refreshCalendar()
    }

    /// Lessons are counted as study hours. Marking a hidden calendar also shows it.
    func setSchedule(_ isSchedule: Bool, of calendar: CalendarInfo) async {
        calendarRoles[calendar.id] = (isSchedule ? CalendarRole.schedule : .shown).rawValue
        await refreshCalendar()
    }

    /// Asks macOS for access. Only ever called from the student's own click.
    func connectCalendar() async {
        _ = await calendarClient.requestAccess()
        calendarConnected = calendarClient.access() == .allowed
        await refreshCalendar()
    }

    func disconnectCalendar() {
        calendarConnected = false
        calendars = []
        fetched = nil
        events = demoEvents
    }

    /// Reads the calendar again. `date` widens the range when another week is looked at.
    func refreshCalendar(around date: Date? = nil) async {
        guard calendarConnected, !awaitingPermissions else { return }
        guard calendarClient.access() == .allowed else {
            // Access was taken away in System Settings. Old events must not stay as if they were current.
            calendars = []
            fetched = nil
            events = []
            return
        }
        let calendar = Swedish.calendar
        func shifted(_ date: Date, weeks: Int) -> Date { calendar.date(byAdding: .weekOfYear, value: weeks, to: date)! }
        var interval = DateInterval(start: shifted(calendar.startOfDay(for: .now), weeks: -5),
                                    end: shifted(.now, weeks: 30))
        if let date, !interval.contains(date) {
            interval = DateInterval(start: min(interval.start, shifted(date, weeks: -2)),
                                    end: max(interval.end, shifted(date, weeks: 2)))
        }
        if let fetched {
            interval = DateInterval(start: min(interval.start, fetched.start), end: max(interval.end, fetched.end))
        }
        let found = await calendarClient.calendars()
        let raw = await calendarClient.events(interval)
        // Disconnected while reading.
        guard calendarConnected else { return }
        calendars = found
        fetched = interval
        let roles = Dictionary(found.map { ($0.id, role(of: $0)) }, uniquingKeysWith: { first, _ in first })
        let colors = Dictionary(found.map { ($0.id, color(of: $0)) }, uniquingKeysWith: { first, _ in first })
        let names = Dictionary(found.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        events = raw.compactMap { event in
            let role = roles[event.calendarID] ?? .shown
            guard role != .hidden else { return nil }
            return EventItem(id: "\(event.calendarID)|\(event.id)", title: event.title, location: event.location, start: event.start,
                             end: event.end, source: role == .schedule ? .timeEdit : .appleCalendar, allDay: event.allDay,
                             color: colors[event.calendarID], notes: event.notes, calendarName: names[event.calendarID] ?? "")
        }
    }
}
