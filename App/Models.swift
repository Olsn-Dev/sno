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

struct TaskItem: Identifiable {
    let id = UUID()
    var title: String
    var due: Date
    var tag: String?
    var important = false
    var done = false
    var completedAt: Date?
}

enum TaskSection: CaseIterable {
    case overdue, today, tomorrow, later

    static func of(_ due: Date, now: Date, calendar: Calendar = Swedish.calendar) -> TaskSection {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let dayAfter = calendar.date(byAdding: .day, value: 2, to: today)!
        if due < today { return .overdue }
        if due < tomorrow { return .today }
        if due < dayAfter { return .tomorrow }
        return .later
    }
}

enum EventSource: CaseIterable { case timeEdit, appleCalendar, canvas }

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

struct Service: Identifiable {
    let id = UUID()
    let name: String
    let subtitle: String
    let effect: String
    let icon: String
    var enabled = true
    var lastSynced: Date
    var health: Double
}
