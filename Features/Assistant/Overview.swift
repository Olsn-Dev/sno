import Foundation

/// What Snø knows about the student's coming days, put together by plain code. All dates are worded here,
/// so that Claude never has to calculate one.
struct OverviewItem: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable { case task, assignment, event, exam, mail, study }

    let id: String
    let kind: Kind
    let title: String
    /// Course, tag, place or sender.
    var detail = ""
    var date: Date?
    var overdue = false
    var allDay = false
    /// Read from the student's own calendar, tasks or calendar link.
    var fromCalendar = false
    /// Read from the student's own mail.
    var fromMail = false
}

enum Overview {
    static let days = 14

    /// The buttons that are answered without Claude.
    enum Question: CaseIterable {
        case ahead, today, week, overdue

        var title: String {
            switch self {
            case .ahead: String(localized: "Vad har jag framför mig?")
            case .today: String(localized: "I dag")
            case .week: String(localized: "Den här veckan")
            case .overdue: String(localized: "Försenat")
            }
        }
    }

    @MainActor
    static func items(state: AppState, study: StudyStore?, now: Date) -> [OverviewItem] {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: days, to: today)!
        var items: [OverviewItem] = []

        for task in state.tasks where !task.done && (task.due.map { $0 < end } ?? true) {
            items.append(OverviewItem(id: "t\(items.count)", kind: .task, title: task.title, detail: task.tag ?? "",
                                      date: task.due, overdue: task.isOverdue(at: now), allDay: task.isAllDay,
                                      fromCalendar: state.isLive))
        }
        var deadlines: [(title: String, due: Date)] = []
        for course in state.courses {
            for assignment in course.assignments {
                deadlines.append((assignment.title, assignment.due))
                guard assignment.status == .notStarted, assignment.due < end else { continue }
                items.append(OverviewItem(id: "a\(items.count)", kind: .assignment, title: assignment.title,
                                          detail: course.name, date: assignment.due, overdue: assignment.due < now,
                                          fromCalendar: state.isLive))
            }
        }
        // Exams are listed once each, however far ahead, with the time the schedule gives.
        let exams = state.scheduledExams(now: now)
        var examDays: Set<String> = []
        func examDay(_ course: String, _ date: Date) -> String { "\(course)|\(calendar.startOfDay(for: date).timeIntervalSince1970)" }
        for exam in exams {
            let course = state.course(of: exam)
            guard examDays.insert(examDay(course?.id ?? exam.title, exam.start)).inserted else { continue }
            items.append(OverviewItem(id: "x\(items.count)", kind: .exam, title: exam.title,
                                      detail: course?.name ?? exam.location, date: exam.start, allDay: exam.allDay,
                                      fromCalendar: state.usesRealCalendar || state.feed != nil))
        }
        let listed = Set(exams.map(\.id))
        for event in state.events where event.end >= now && event.start < end && !listed.contains(event.id) && !state.isHandedIn(event) {
            // A deadline also shown in the calendar is listed once, as the assignment. When unsure both are shown,
            // since a double is harmless and a hidden deadline is not.
            if event.source == .feed, deadlines.contains(where: {
                calendar.isDate($0.due, inSameDayAs: event.start) && !stems($0.title).isDisjoint(with: stems(event.title))
            }) { continue }
            // A deadline counts as an assignment, so that it is reminded of. Whether it is handed in is not known, and
            // so one that has passed is not called late.
            items.append(OverviewItem(id: "e\(items.count)", kind: event.deadline == nil ? .event : .assignment,
                                      title: event.title, detail: event.location,
                                      date: event.deadline ?? max(event.start, today), allDay: event.allDay,
                                      fromCalendar: state.usesRealCalendar || state.feed != nil))
        }
        for mail in state.mails where mail.unread && !mail.archived && !mail.isAd {
            items.append(OverviewItem(id: "m\(items.count)", kind: .mail, title: mail.subject, detail: mail.sender,
                                      date: mail.date, fromMail: state.mailConnected))
        }
        if let study {
            for course in state.courses {
                let saved = study.study(course.id)
                // A date from the study plan says which day, not what time.
                if let exam = saved.examDate, exam >= today, !examDays.contains(examDay(course.id, exam)) {
                    items.append(OverviewItem(id: "x\(items.count)", kind: .exam, title: String(localized: "Tenta"),
                                              detail: course.name, date: exam, allDay: true))
                }
                let due = saved.dueCards(at: now).count
                if due > 0 {
                    items.append(OverviewItem(id: "s\(items.count)", kind: .study,
                                              title: String(localized: "Kort att repetera: \(due)"), detail: course.name))
                }
            }
        }
        return items.sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
    }

    /// The first letters of the words that say what a deadline is about.
    private static func stems(_ text: String) -> Set<String> {
        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        return Set(words.filter { $0.count > 3 && !$0.hasPrefix("inlämn") && !$0.hasPrefix("uppgift") && !$0.hasPrefix("assign") && !$0.hasPrefix("submi") }
            .map { String($0.prefix(6)) })
    }

    static func answer(_ question: Question, from items: [OverviewItem], now: Date) -> [OverviewItem] {
        let calendar = Swedish.calendar
        let dated = items.filter { $0.kind != .mail }
        switch question {
        case .overdue:
            return dated.filter(\.overdue)
        case .today:
            return dated.filter { $0.date.map { calendar.isDate($0, inSameDayAs: now) } ?? false }
        case .week:
            let week = calendar.dateInterval(of: .weekOfYear, for: now)!
            return dated.filter { $0.date.map { $0 >= calendar.startOfDay(for: now) && $0 < week.end } ?? false }
        case .ahead:
            return dated
        }
    }

    /// Such as "tisdag 29 december 13:15, om 3 dagar".
    static func when(_ date: Date, now: Date, allDay: Bool = false) -> String {
        let calendar = Swedish.calendar
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        let relative = switch days {
        case 0: String(localized: "i dag")
        case 1: String(localized: "i morgon")
        case -1: String(localized: "i går")
        case 2...: String(localized: "om \(days) dagar")
        default: String(localized: "för \(-days) dagar sedan")
        }
        let day = Swedish.string(date, .dateTime.weekday(.wide).day().month(.wide))
        return "\(day) \(allDay ? String(localized: "hela dagen") : Swedish.time(date)), \(relative)"
    }
}
