import Foundation

extension AppState {
    /// The next exam of the course in the student's calendar. Only words settle it, so that a date is never
    /// guessed, and passes about an exam are not the exam.
    func scheduledExam(for courseKey: String, now: Date = .now) -> EventItem? {
        guard let course = courses.first(where: { $0.id == courseKey }) else { return nil }
        let aboutAnExam = ["övning", "genomgång", "anmäl", "repetition", "visning", "förberedelse", "inför"]
        return events.filter { event in
            let title = event.title.lowercased()
            guard event.start > now, LessonKind.from(title) == .exam,
                  !aboutAnExam.contains(where: title.contains) else { return false }
            let text = "\(event.title) \(event.location) \(event.notes)"
            return text.localizedCaseInsensitiveContains(course.name)
                || !course.code.isEmpty && text.localizedCaseInsensitiveContains(course.code)
        }
        .min { $0.start < $1.start }
    }

    /// The date the student chose, while it is still ahead, and otherwise the one in the calendar.
    func examDate(for courseKey: String, chosen: Date?, now: Date = .now) -> Date? {
        if let chosen, chosen >= Swedish.calendar.startOfDay(for: now) { return chosen }
        return scheduledExam(for: courseKey, now: now)?.start ?? chosen
    }
}
