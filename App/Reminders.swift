import SwiftUI
import UserNotifications

struct Reminder: Equatable, Sendable {
    var id: String
    var title: String
    var body: String
    var date: Date
}

/// The evening before: one notification for a day's tasks, and one for each exam. Hand-ins and exams can also be
/// reminded of some days ahead.
enum Reminders {
    static func plan(_ items: [OverviewItem], now: Date, lead: Int = 0) -> [Reminder] {
        let calendar = Swedish.calendar
        func evening(before date: Date, days: Int = 1) -> Date? {
            guard let day = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: date)),
                  let at = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day), at > now else { return nil }
            return at
        }
        var reminders: [Reminder] = []
        let exams = items.filter { $0.kind == .exam }
        // A task that is the student's note of an exam would otherwise ring beside the exam's own.
        func repeatsAnExam(_ task: OverviewItem) -> Bool {
            guard let date = task.date, LessonKind.isExam(task.title) else { return false }
            return exams.contains { exam in
                guard let day = exam.date, calendar.isDate(day, inSameDayAs: date) else { return false }
                return task.detail.isEmpty || exam.detail.isEmpty || task.detail == exam.detail
                    || task.title.localizedCaseInsensitiveContains(exam.detail)
            }
        }
        let tasks = items.filter { ($0.kind == .task || $0.kind == .assignment) && !repeatsAnExam($0) }
        let days = Dictionary(grouping: tasks.filter { $0.date != nil }) { calendar.startOfDay(for: $0.date!) }
        for (day, due) in days {
            guard let at = evening(before: day) else { continue }
            reminders.append(Reminder(
                id: "tasks-\(Int(day.timeIntervalSince1970))",
                title: due.count == 1 ? String(localized: "I morgon: \(due[0].title)")
                    : String(localized: "\(due.count) saker att lämna i morgon"),
                body: due.count == 1 ? due[0].detail : due.map(\.title).sorted().joined(separator: ", "),
                date: at))
        }
        for exam in exams {
            guard let date = exam.date, let at = evening(before: date) else { continue }
            reminders.append(Reminder(id: "exam-\(Int(date.timeIntervalSince1970))-\(exam.detail)",
                                      title: String(localized: "Tenta i morgon"),
                                      body: [exam.title, exam.detail].filter { !$0.isEmpty }.joined(separator: " · "),
                                      date: at))
        }
        if lead > 1 {
            // Tasks are left out, as most of them are small.
            for (day, due) in days {
                let handIns = due.filter { $0.kind == .assignment }
                guard !handIns.isEmpty, let at = evening(before: day, days: lead) else { continue }
                reminders.append(Reminder(
                    id: "early-\(Int(day.timeIntervalSince1970))",
                    title: handIns.count == 1 ? String(localized: "Om \(lead) dagar: \(handIns[0].title)")
                        : String(localized: "\(handIns.count) saker att lämna om \(lead) dagar"),
                    body: handIns.count == 1 ? handIns[0].detail : handIns.map(\.title).sorted().joined(separator: ", "),
                    date: at))
            }
            for exam in exams {
                guard let date = exam.date, let at = evening(before: date, days: lead) else { continue }
                reminders.append(Reminder(id: "early-exam-\(Int(date.timeIntervalSince1970))-\(exam.detail)",
                                          title: String(localized: "Tenta om \(lead) dagar"),
                                          body: [exam.title, exam.detail].filter { !$0.isEmpty }.joined(separator: " · "),
                                          date: at))
            }
        }
        // macOS keeps at most 64 waiting.
        return Array(reminders.sorted { ($0.date, $0.id) < ($1.date, $1.id) }.prefix(60))
    }
}

extension Reminders {
    /// The daily one, at five in the afternoon, only for days with something to do.
    static func levels(_ days: [Date: Int], now: Date) -> [Reminder] {
        days.compactMap { day, count in
            guard let at = Swedish.calendar.date(bySettingHour: 17, minute: 0, second: 0, of: day), at > now else { return nil }
            return Reminder(id: "levels-\(Int(day.timeIntervalSince1970))", title: String(localized: "Dags för en nivå"),
                            body: String(localized: "\(count) nivåer väntar i dag. En räcker för att komma igång."), date: at)
        }
        .sorted { $0.date < $1.date }
    }
}

struct ReminderClient: Sendable {
    /// Asks macOS for permission, the first time with a question to the student.
    var authorize: @Sendable () async -> Bool
    /// Exchanges everything that is waiting.
    var replace: @Sendable ([Reminder]) async -> Void

    static let none = ReminderClient(authorize: { false }, replace: { _ in })

    static let live = ReminderClient(
        authorize: {
            (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true
        },
        replace: { reminders in
            let center = UNUserNotificationCenter.current()
            center.removeAllPendingNotificationRequests()
            for reminder in reminders {
                let content = UNMutableNotificationContent()
                content.title = reminder.title
                content.body = reminder.body
                content.sound = .default
                let when = Swedish.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
            }
        })
}

/// Shows the notification also while Snø is in front.
final class ReminderPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = ReminderPresenter()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

extension AppState {
    func reminders(study: StudyStore?, now: Date = .now) -> [Reminder] {
        guard remindersOn, hasOwnData else { return [] }
        var all = Reminders.plan(Overview.items(state: self, study: study, now: now), now: now, lead: reminderLead)
        if dailyReminderOn, let study { all += Reminders.levels(levelsAhead(study, now: now), now: now) }
        return all
    }

    /// How many levels the plans put on each of the coming seven days, without what is done today.
    func levelsAhead(_ study: StudyStore, now: Date = .now) -> [Date: Int] {
        var count: [Date: Int] = [:]
        let calendar = Swedish.calendar
        let end = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: now))!
        for course in plannedCourses(study) {
            for day in study.plan(for: course.key, exam: course.exam, now: now)
            where day.date < end && !day.topics.isEmpty && !study.isDone(course.key, day.date) {
                count[day.date, default: 0] += day.topics.count
            }
        }
        return count
    }

    /// One exchange at a time, and only the latest list, so that two cannot mix.
    @discardableResult
    func scheduleReminders(_ reminders: [Reminder]) -> Task<Void, Never> {
        reminderRound += 1
        let round = reminderRound, previous = reminderWork, client = reminderClient
        let work = Task { [weak self] in
            await previous?.value
            guard self?.reminderRound == round else { return }
            await client.replace(reminders)
        }
        reminderWork = work
        return work
    }

    func setReminders(_ on: Bool) async {
        reminderProblem = nil
        guard on else {
            remindersOn = false
            await scheduleReminders([]).value
            return
        }
        if await reminderClient.authorize() {
            remindersOn = true
        } else {
            reminderProblem = String(localized: "macOS tillåter inte notiser från Snø. Ändra det under Systeminställningar, Notiser.")
        }
    }
}
