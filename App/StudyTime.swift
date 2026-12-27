import SwiftUI

/// Snø keeps the study time by itself: working on a course counts, without starting the timer.
extension AppState {
    /// A longer silence than this was a break, and none of it counts.
    static let longestPause: TimeInterval = 5 * 60

    /// Called when the student does something in a course. The time since the last time is added to it.
    func studied(_ course: String, now: Date = .now) {
        defer { lastStudied = now }
        // The timer counts its own work, so nothing is counted twice.
        if focus.isRunning && focusPlan.phase(at: focus.elapsed(at: now)).isWork { return }
        guard let last = lastStudied else { return }
        let gap = now.timeIntervalSince(last)
        guard gap >= 1, gap <= Self.longestPause else { return }
        focusEntries.add(seconds: Int(gap), course: course, at: now)
        focusFile?.save(focusEntries)
        addLevelTime(Int(gap), course: course)
    }

    func addLevelTime(_ seconds: Int, course: String?) {
        guard studySession?.isLevel == true, studySession?.courseKey == course else { return }
        studySession?.seconds += seconds
    }

    /// Study time this week, over all courses, in seconds.
    func studyWeek(now: Date = .now) -> Int {
        let monday = Swedish.week(of: now)[0]
        return focusEntries.filter { $0.day >= monday }.reduce(0) { $0 + $1.seconds }
    }
}

extension View {
    /// Counts as study time when the value changes, such as while an answer is typed.
    func countsAsStudy<Value: Equatable>(_ course: String, on value: Value) -> some View {
        modifier(StudyCounter(course: course, value: value))
    }
}

private struct StudyCounter<Value: Equatable>: ViewModifier {
    let course: String
    let value: Value
    @Environment(AppState.self) private var state: AppState?

    func body(content: Content) -> some View {
        content.onChange(of: value) { state?.studied(course) }
    }
}
