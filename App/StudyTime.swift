import SwiftUI

/// Snø keeps the study time by itself. A sitting under way counts as long as the Mac is in use, and working
/// on a course outside a sitting counts too.
extension AppState {
    /// A longer silence than this was a break, and none of it counts.
    static let longestPause: TimeInterval = 5 * 60

    /// This long without touching the Mac and the sitting under way is paused.
    static let idleLimit: TimeInterval = 15 * 60

    /// Called every half minute. `idle` is the time since the Mac was last touched. A quiet stretch counts once
    /// the student is back, so reading is study time, and it counts for nothing when the sitting gets paused.
    func tickStudy(idle: TimeInterval, test: LevelTest? = nil, now: Date = .now) {
        guard let session = studySession else { return }
        let active = now.addingTimeInterval(-idle)
        let from = max(countedTo ?? session.startedAt, session.startedAt)
        // The second test is for a Mac that slept, where nothing ticked in the meantime.
        guard idle < Self.idleLimit, active.timeIntervalSince(from) < Self.idleLimit else {
            pauseStudy(test: test, idle: true, now: now)
            setStudyTool(.path, for: session.courseKey)
            return
        }
        let seconds = Int(active.timeIntervalSince(from))
        guard seconds >= 1 else { return }
        countedTo = active
        // The timer counts its own work, and its breaks are breaks.
        if focus.isRunning { return }
        focusEntries.add(seconds: seconds, course: session.courseKey, at: now)
        focusFile?.save(focusEntries)
        addLevelTime(seconds, course: session.courseKey)
    }

    /// Called when the student does something in a course. The time since the last time is added to it.
    func studied(_ course: String, now: Date = .now) {
        defer { lastStudied = now }
        // A sitting under way is counted by the clock.
        guard studySession == nil else { return }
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
