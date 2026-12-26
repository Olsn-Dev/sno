import EventKit

/// A calendar in Apple Calendar, as far as Snø needs to know it.
struct CalendarInfo: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let account: String
    var isBirthdays = false
}

struct CalendarEvent: Equatable, Sendable {
    let id: String
    let calendarID: String
    let title: String
    let location: String
    let start: Date
    let end: Date
    var allDay = false
    var notes = ""
}

/// Reading Apple Calendar. There is deliberately no way here to create, change or delete anything: macOS has no
/// read-only permission, so the promise is kept by this being the only file that touches EventKit.
struct CalendarClient: Sendable {
    enum Access: Sendable { case notAsked, allowed, denied }

    var access: @Sendable () -> Access
    var requestAccess: @Sendable () async -> Bool
    var calendars: @Sendable () async -> [CalendarInfo]
    var events: @Sendable (_ interval: DateInterval) async -> [CalendarEvent]

    static let changed = Notification.Name.EKEventStoreChanged

    /// Used by tests, which must never reach the real calendar.
    static let none = CalendarClient(access: { .notAsked }, requestAccess: { false }, calendars: { [] }, events: { _ in [] })

    static func apple() -> CalendarClient {
        let reader = CalendarReader()
        return CalendarClient(
            access: {
                switch EKEventStore.authorizationStatus(for: .event) {
                case .fullAccess: .allowed
                case .notDetermined: .notAsked
                default: .denied
                }
            },
            requestAccess: { await reader.requestAccess() },
            calendars: { await reader.calendars() },
            events: { await reader.events(in: $0) })
    }
}

private actor CalendarReader {
    private var store = EKEventStore()

    func requestAccess() async -> Bool {
        let granted = (try? await store.requestFullAccessToEvents()) ?? false
        // A store created before access was given does not see the calendars.
        if granted { store = EKEventStore() }
        return granted
    }

    func calendars() -> [CalendarInfo] {
        store.calendars(for: .event).map {
            CalendarInfo(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "",
                         isBirthdays: $0.type == .birthday)
        }
        .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    /// Attendees are never read. Notes are only shown when the student opens an event.
    func events(in interval: DateInterval) -> [CalendarEvent] {
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
        return store.events(matching: predicate).compactMap { event in
            guard event.status != .canceled,
                  event.attendees?.first(where: \.isCurrentUser)?.participantStatus != .declined,
                  let start = event.startDate, let end = event.endDate, let calendar = event.calendar else { return nil }
            // Repeats of an event share their identifier, so the start is part of the id.
            return CalendarEvent(id: "\(event.eventIdentifier ?? event.calendarItemIdentifier)|\(start.timeIntervalSince1970)",
                                 calendarID: calendar.calendarIdentifier, title: event.title ?? "",
                                 location: event.location ?? "", start: start, end: end, allDay: event.isAllDay,
                                 notes: String((event.notes ?? "").prefix(4000)))
        }
    }
}
