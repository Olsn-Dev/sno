import Foundation

/// What the notch menu says about one course: where the student is on its path.
struct NotchPath: Equatable {
    struct Level: Equatable, Identifiable {
        var id: Int { number }
        let number: Int
        let topic: String
        let passed: Bool
    }

    let course: String
    let name: String
    /// Only the levels around the next one, so that they fit.
    let shown: [Level]
    let left: Int
    let next: Level?
    let daysToExam: Int?
    let isPlanned: Bool

    static let most = 6

    /// The level the button names, when there is one to go on with.
    var levelToContinue: Level? { isPlanned ? next : nil }

    /// The next level not cleared, with those around it. With all cleared, the last ones.
    static func window(_ levels: [Level], most: Int = most) -> [Level] {
        guard levels.count > most else { return levels }
        let next = levels.firstIndex { !$0.passed } ?? levels.count - 1
        let start = min(max(0, next - 2), levels.count - most)
        return Array(levels[start..<start + most])
    }
}

extension AppState {
    /// Goes where the button says: to the level it names, or else to what is next in the course.
    func openNotchPath(_ path: NotchPath, store: StudyStore) {
        guard let level = path.levelToContinue else {
            startStudying(path.course, store: store)
            return
        }
        beginLevel(level.topic, course: path.course)
    }

    /// The course whose exam comes first among those with a path, or else the first course.
    func notchCourse(study: StudyStore, now: Date = .now) -> String? {
        let planned = courses.compactMap { course -> (String, Date)? in
            let exam = examDate(for: course.id, chosen: study.study(course.id).examDate, now: now)
            guard let exam, study.isPlanned(course.id, exam: exam, now: now) else { return nil }
            return (course.id, exam)
        }
        return planned.min { $0.1 < $1.1 }?.0 ?? courses.first?.id
    }

    func notchPath(study: StudyStore, now: Date = .now) -> NotchPath? {
        guard let key = notchCourse(study: study, now: now), let course = courses.first(where: { $0.id == key }) else { return nil }
        let exam = examDate(for: key, chosen: study.study(key).examDate, now: now)
        let planned = study.isPlanned(key, exam: exam, now: now)
        let levels = study.levels(for: key, exam: exam, now: now).enumerated().map {
            NotchPath.Level(number: $0.offset + 1, topic: $0.element, passed: study.isPassed(key, $0.element))
        }
        let days = exam.flatMap { exam -> Int? in
            let calendar = Swedish.calendar
            return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: exam)).day
        }
        return NotchPath(course: key, name: course.name, shown: planned ? NotchPath.window(levels) : [],
                         left: levels.count { !$0.passed }, next: levels.first { !$0.passed },
                         daysToExam: days.flatMap { $0 >= 0 ? $0 : nil }, isPlanned: planned)
    }
}

#if DEBUG
extension NotchPath {
    static let sample = NotchPath(course: "", name: "Termodynamik",
                                  shown: window((1...9).map { Level(number: $0, topic: "Ämne \($0)", passed: $0 < 6) }),
                                  left: 4, next: Level(number: 6, topic: "Ämne 6", passed: false), daysToExam: 3, isPlanned: true)
}
#endif
