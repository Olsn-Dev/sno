import Foundation

/// What kind of pass a lesson in the schedule is, and so what there is to do before it.
enum LessonKind: String, CaseIterable, Sendable {
    case exam = "TENTA", lab = "LABB", seminar = "SEMINARIUM", presentation = "REDOVISNING"
    case handIn = "INLÄMNING", exercise = "ÖVNING", lecture = "FÖRELÄSNING", other = "ANNAT"

    /// Words that settle the kind without asking any model. Order matters.
    private static let words: [(LessonKind, [String])] = [
        (.exam, ["tenta", "examination", "dugga", "exam"]),
        (.lab, ["laboration", "labb", "lab "]),
        (.seminar, ["seminari", "seminar"]),
        (.presentation, ["redovisning", "presentation", "opposition"]),
        (.handIn, ["inlämning", "deadline", "hand in", "hand-in", "submission"]),
        (.exercise, ["räkneövning", "räknestuga", "övning", "lektion", "exercise", "tutorial"]),
        (.lecture, ["föreläsning", "lecture", "fö "]),
    ]

    static func from(_ title: String) -> LessonKind? {
        let title = title.lowercased() + " "
        return words.first { $0.1.contains(where: title.contains) }?.0
    }

    func task(for subject: String) -> String? {
        switch self {
        case .exam: String(localized: "Plugga inför tentan: \(subject)")
        case .lab: String(localized: "Förbered labben: \(subject)")
        case .seminar: String(localized: "Förbered seminariet: \(subject)")
        case .presentation: String(localized: "Öva på redovisningen: \(subject)")
        case .handIn: String(localized: "Lämna in: \(subject)")
        case .exercise: String(localized: "Räkna inför övningen: \(subject)")
        case .lecture: String(localized: "Läs inför föreläsningen: \(subject)")
        case .other: nil
        }
    }

    /// How many days before the pass the task should be done.
    var daysBefore: Int {
        switch self {
        case .exam: 3
        case .handIn: 0
        default: 1
        }
    }
}

struct TaskSuggestion: Identifiable, Equatable {
    var id: String { "\(title)|\(due.timeIntervalSince1970)" }
    let title: String
    let due: Date
    let lesson: Date
    var course: String?
}

extension AppState {
    /// Lessons in the student's schedule within a week, exams within three weeks, turned into things to do.
    /// Nothing is added until the student picks it.
    func suggestedTasks(now: Date = .now) async -> [TaskSuggestion] {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, from date: Date) -> Date { calendar.date(byAdding: .day, value: offset, to: date)! }
        var found: [TaskSuggestion] = []
        var asked: [String: LessonKind] = [:]
        let lessons = events.filter { $0.source == .timeEdit && $0.start > now && $0.start < day(21, from: today) }
            .sorted { $0.start < $1.start }
        for lesson in lessons {
            var kind = LessonKind.from(lesson.title)
            if kind == nil {
                if let known = asked[lesson.title] {
                    kind = known
                } else {
                    kind = await mailModel.lessonKind(lesson.title) ?? .other
                    asked[lesson.title] = kind
                }
            }
            guard let kind, kind == .exam || lesson.start < day(7, from: today) else { continue }
            let course = courses.first {
                lesson.title.localizedCaseInsensitiveContains($0.name)
                    || !$0.code.isEmpty && lesson.title.localizedCaseInsensitiveContains($0.code)
            }
            guard let title = kind.task(for: course?.name ?? lesson.title) else { continue }
            let due = max(today, day(-kind.daysBefore, from: calendar.startOfDay(for: lesson.start)))
            // One of each a day, and nothing the student already has.
            guard !found.contains(where: { $0.title == title && $0.due == due }),
                  !tasks.contains(where: { $0.title == title && $0.isDue(on: due) }) else { continue }
            found.append(TaskSuggestion(title: title, due: due, lesson: lesson.start, course: course?.id))
        }
        return found.sorted { $0.due < $1.due }
    }
}
