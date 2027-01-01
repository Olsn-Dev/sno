import Foundation

/// One thing worth the student's attention, built from their own data.
struct Notice: Identifiable {
    /// Stays the same between launches, so that a seen notice stays seen.
    let id: String
    let icon: String
    let title: String
    let detail: String
    let page: Page
    var badge: Emblem?
}

extension AppState {
    func notices(now: Date = .now) -> [Notice] {
        let calendar = Swedish.calendar
        var found: [Notice] = []
        for task in tasks.sorted(by: TaskItem.byDue) where !task.done {
            guard let due = task.due, task.isOverdue(at: now) || task.isDue(on: now) else { continue }
            let late = task.isOverdue(at: now)
            found.append(Notice(id: "task:\(task.id):\(late)", icon: late ? "exclamationmark.circle" : "checklist",
                                title: task.title,
                                detail: late ? String(localized: "Försenad sedan \(Swedish.string(due, .dateTime.day().month(.abbreviated)))")
                                    : String(localized: "Ska göras i dag"),
                                page: .tasks, badge: badge(for: task)))
        }
        let end = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now))!
        for event in events.sorted(by: { $0.start < $1.start }) where event.end > now && event.start < end && !event.allDay && !isHandedIn(event) {
            found.append(Notice(id: "event:\(event.id):\(event.start.timeIntervalSince1970)", icon: "calendar",
                                title: event.title, detail: Overview.when(event.start, now: now), page: .calendar))
        }
        for mail in mails where MailFilter.isCalm(mail, now: now) {
            found.append(Notice(id: "mail:\(mail.source?.key ?? mail.subject)", icon: "envelope",
                                title: mail.subject, detail: mail.sender, page: .inbox))
        }
        for course in courses {
            for text in course.announcements {
                found.append(Notice(id: "course:\(course.id):\(text)", icon: "megaphone", title: text,
                                    detail: course.name, page: .courses, badge: badge(for: course)))
            }
        }
        return found
    }

    var hasUnseenNotices: Bool { notices().contains { !seenNotices.contains($0.id) } }

    /// Only the current ones are remembered, so the list does not grow forever.
    func markNoticesSeen() { seenNotices = Set(notices().map(\.id)) }
}
