import Foundation

extension LessonKind {
    /// The exam itself, and not a pass about one or a degree project.
    static func isExam(_ title: String) -> Bool {
        let title = title.lowercased()
        let other = ["övning", "genomgång", "anmäl", "repetition", "visning", "förberedelse", "inför", "examensarbete",
                     "exercise", "review", "registration", "sign up", "preparation", "walkthrough", "thesis", "mock", "practice", "example", "revision"]
        return from(title) == .exam && !other.contains(where: title.contains)
    }
}

extension AppState {
    /// The exams ahead in the schedule, or in any calendar when none is marked as the schedule.
    func scheduledExams(now: Date = .now) -> [EventItem] {
        // With a school schedule connected, only that one counts.
        let hasSchedule = events.contains { $0.source == .timeEdit }
        return examCandidates
            .filter { (!hasSchedule || $0.source == .timeEdit) && $0.start > now }
            .sorted { $0.start < $1.start }
    }

    func course(of exam: EventItem) -> Course? {
        let text = "\(exam.title) \(exam.location) \(exam.notes)"
        return courses.first {
            text.localizedCaseInsensitiveContains($0.name) || !$0.code.isEmpty && text.localizedCaseInsensitiveContains($0.code)
        }
    }

    /// The next exam of the course. Only words settle it, so that a date is never guessed.
    func scheduledExam(for courseKey: String, now: Date = .now) -> EventItem? {
        scheduledExams(now: now).first { course(of: $0)?.id == courseKey }
    }

    /// The date the student chose, while it is still ahead, and otherwise the one in the calendar.
    func examDate(for courseKey: String, chosen: Date?, now: Date = .now) -> Date? {
        if let chosen, chosen >= Swedish.calendar.startOfDay(for: now) { return chosen }
        return scheduledExam(for: courseKey, now: now)?.start ?? chosen
    }
}
