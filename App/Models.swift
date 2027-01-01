import Foundation

struct Assignment: Identifiable {
    enum Status { case notStarted, submitted, graded }
    let id = UUID()
    let title: String
    let due: Date
    var status: Status = .notStarted
    var grade: String?
}

struct Course: Identifiable {
    let id: String
    let name: String
    let code: String
    let progress: Double
    let assignments: [Assignment]
    let announcements: [String]
    let grade: String
}

struct TaskItem: Identifiable, Codable {
    var id = UUID()
    var title: String
    var due: Date?
    /// Optional so that task files written before it still load.
    var allDay: Bool?
    /// Set for tasks that live in TickTick.
    var remote: RemoteTask?
    var tag: String?
    /// The course the student says the task belongs to.
    var course: String?
    var important = false
    var done = false
    var completedAt: Date?

    var isAllDay: Bool { allDay == true }

    /// A task for a whole day is late when the day is over, one with a time when the time has passed.
    func isOverdue(at now: Date, calendar: Calendar = Swedish.calendar) -> Bool {
        guard !done, let due else { return false }
        return isAllDay ? due < calendar.startOfDay(for: now) : due < now
    }

    func isDue(on day: Date, calendar: Calendar = Swedish.calendar) -> Bool {
        due.map { calendar.isDate($0, inSameDayAs: day) } ?? false
    }

    /// Dated tasks first, earliest at the top.
    static func byDue(_ a: TaskItem, _ b: TaskItem) -> Bool { (a.due ?? .distantFuture) < (b.due ?? .distantFuture) }
}

struct RemoteTask: Codable, Hashable {
    let id: String
    let projectId: String
}

enum TaskSection: CaseIterable {
    case overdue, today, tomorrow, later, noDate

    static func of(_ due: Date?, now: Date, calendar: Calendar = Swedish.calendar) -> TaskSection {
        guard let due else { return .noDate }
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let dayAfter = calendar.date(byAdding: .day, value: 2, to: today)!
        if due < today { return .overdue }
        if due < tomorrow { return .today }
        if due < dayAfter { return .tomorrow }
        return .later
    }
}

enum EventSource: CaseIterable { case timeEdit, appleCalendar, feed }

struct EventItem: Identifiable {
    var id = UUID().uuidString
    let title: String
    let location: String
    let start: Date
    let end: Date
    let source: EventSource
    var allDay = false
    /// The colour the student gave its calendar. Nil for demo events.
    var color: CalendarColor?
    /// Shown in the event's details. Never sent anywhere.
    var notes = ""
    var calendarName = ""
    /// Set when it is the last time to hand something in, and not something to go to.
    var deadline: Date?
}

struct MailThread: Identifiable {
    var id = UUID()
    let sender: String
    let subject: String
    var messages: [String]
    let date: Date
    var unread = false
    var starred = false
    var school = false
    var archived = false
    /// Set for real mail, which is read only.
    var source: MailMessage?
    /// Put away under its own filter. Set by Snø only, nothing is moved in Mail.
    var isAd = false
    /// Why the calm view shows it.
    var need: MailNeed?
}
