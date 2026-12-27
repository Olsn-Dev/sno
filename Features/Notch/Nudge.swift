import Foundation

/// Something Snø peeks out to say.
struct Nudge: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case lecture, deadline, exam, paused, study, focus, cheer }
    enum Action: Equatable, Sendable {
        case none, study(course: String), resume(course: String, topic: String, isLevel: Bool), tasks
    }

    /// The same thing on the same day has the same id, so that it is only said once.
    let id: String
    let kind: Kind
    let title: String
    let detail: String
    var action = Action.none

    /// Whether it only tells, and needs no answer.
    var tellsOnly: Bool { action == .none }
}

/// What has been said and what the student has answered. Kept between launches.
struct NudgeLog: Codable, Equatable, Sendable {
    var day = Date.distantPast
    var said: [String] = []
    var last = Date.distantPast
    /// Asked for by the student: nothing at all is said.
    var quietUntil = Date.distantPast
    /// An answer of later: only what can be put off waits.
    var laterUntil = Date.distantPast
    /// The day the student said no to being reminded to study.
    var noStudyDay = Date.distantPast

    /// A new day starts over, but for a quiet time that reaches into it.
    mutating func turn(to now: Date) {
        let today = Swedish.calendar.startOfDay(for: now)
        guard day != today else { return }
        day = today
        said = []
    }

    mutating func say(_ nudge: Nudge, at now: Date) {
        turn(to: now)
        said.append(nudge.id)
        last = now
    }

    /// Waits an hour, and then the same thing may be said again. Lessons and the timer do not wait.
    mutating func later(_ nudge: Nudge, at now: Date) {
        laterUntil = now.addingTimeInterval(3600)
        said.removeAll { $0 == nudge.id }
    }

    mutating func notToday(at now: Date) {
        noStudyDay = Swedish.calendar.startOfDay(for: now)
    }

    mutating func quietForTheDay(at now: Date) {
        quietUntil = Swedish.calendar.date(byAdding: .day, value: 1, to: Swedish.calendar.startOfDay(for: now))!
    }

    func isQuiet(at now: Date) -> Bool { quietUntil > now }
}

/// When Snø may speak up, and about what. Plain rules on plain facts.
enum NudgeRules {
    struct Lesson: Equatable {
        let title: String
        let place: String
        let start: Date
        let end: Date
    }

    struct Paused: Equatable {
        let course: String
        let name: String
        let topic: String
        let isLevel: Bool
        let at: Date
    }

    struct Facts {
        var now: Date
        var lessons: [Lesson] = []
        var items: [OverviewItem] = []
        var paused: Paused?
        /// All courses, to tell which one an exam is in.
        var courses: [(key: String, name: String)] = []
        /// A course with something left to study today, and whether it has a plan with levels.
        var suggestion: (key: String, name: String, planned: Bool)?
        var clearedToday = false
        /// The student is at work already, in the app or with the timer.
        var studying = false
        /// macOS already tells about deadlines the evening before.
        var remindersOn = false
    }

    static let mostADay = 4
    static let apart: TimeInterval = 45 * 60

    static func next(_ facts: Facts, log: NudgeLog) -> Nudge? {
        let now = facts.now, calendar = Swedish.calendar
        var log = log
        log.turn(to: now)
        let hour = calendar.component(.hour, from: now)
        guard hour >= 8, hour < 22, !log.isQuiet(at: now), !facts.studying,
              // Never in the middle of a lesson.
              !facts.lessons.contains(where: { $0.start <= now && now < $0.end }) else { return nil }
        func unsaid(_ nudge: Nudge) -> Nudge? { log.said.contains(nudge.id) ? nil : nudge }
        // A lesson about to start cannot wait for its turn.
        for lesson in facts.lessons.sorted(by: { $0.start < $1.start }) {
            let minutes = Int((lesson.start.timeIntervalSince(now) / 60).rounded(.up))
            guard minutes > 0, minutes <= 15 else { continue }
            if let nudge = unsaid(Nudge(id: "lecture:\(lesson.start.timeIntervalSince1970)", kind: .lecture,
                                        title: String(localized: "\(lesson.title) om \(minutes) min"), detail: lesson.place)) {
                return nudge
            }
        }
        guard log.laterUntil <= now, log.said.filter({ !$0.hasPrefix("lecture:") }).count < mostADay,
              now.timeIntervalSince(log.last) >= apart else { return nil }
        let today = calendar.startOfDay(for: now)
        func days(to date: Date) -> Int { calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0 }

        if !facts.remindersOn {
            for item in facts.items where (item.kind == .task || item.kind == .assignment) && !item.overdue {
                guard let date = item.date, (0...1).contains(days(to: date)) else { continue }
                if let nudge = unsaid(Nudge(id: "deadline:\(item.title):\(date.timeIntervalSince1970)", kind: .deadline, title: item.title,
                                            detail: days(to: date) == 0 ? String(localized: "Ska lämnas i dag")
                                                : String(localized: "Ska lämnas i morgon"), action: .tasks)) {
                    return nudge
                }
            }
        }
        // The rest is about studying, which the student can turn down for the day.
        guard log.noStudyDay != today else { return nil }
        for item in facts.items where item.kind == .exam {
            // macOS already speaks of it the evening before.
            guard let date = item.date, (facts.remindersOn ? 2...3 : 1...3).contains(days(to: date)) else { continue }
            let name = item.detail.isEmpty ? item.title : item.detail
            // Only the exam's own course is offered.
            let action = facts.courses.first { $0.name == item.detail }.map { Nudge.Action.study(course: $0.key) } ?? .none
            if let nudge = unsaid(Nudge(id: "exam:\(name):\(calendar.startOfDay(for: date).timeIntervalSince1970)", kind: .exam,
                                        title: days(to: date) == 1 ? String(localized: "Tentan i \(name) är i morgon")
                                            : String(localized: "Tentan i \(name) om \(days(to: date)) dagar"),
                                        detail: action == .none ? String(localized: "Den närmar sig.")
                                            : String(localized: "Ska vi plugga en stund?"), action: action)) {
                return nudge
            }
        }
        // Not the moment it was put aside.
        if let paused = facts.paused, now.timeIntervalSince(paused.at) >= 30 * 60, days(to: paused.at) >= -2 {
            if let nudge = unsaid(Nudge(id: "paused:\(paused.course):\(paused.topic)", kind: .paused,
                                        title: String(localized: "Ska vi fortsätta?"),
                                        detail: String(localized: "Du pausade \(paused.topic) i \(paused.name)."),
                                        action: .resume(course: paused.course, topic: paused.topic, isLevel: paused.isLevel))) {
                return nudge
            }
        }
        if hour >= 15, !facts.clearedToday, let course = facts.suggestion {
            return unsaid(Nudge(id: "study", kind: .study, title: String(localized: "Dags att plugga?"),
                                detail: course.planned ? String(localized: "En nivå i \(course.name) räcker för i dag.")
                                    : String(localized: "Ska vi plugga lite i \(course.name)?"),
                                action: .study(course: course.key)))
        }
        return nil
    }

    /// A full-screen window fills the screen but for, at most, the strip beside the notch. A zoomed one starts
    /// below the menu bar, which is a point taller than that.
    static func fillsScreen(_ window: CGRect, screen: CGSize, topInset: CGFloat) -> Bool {
        window.width >= screen.width && window.minY <= topInset && window.maxY >= screen.height - 1
    }
}
