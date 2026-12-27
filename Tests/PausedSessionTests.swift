import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct PausedSessionTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func state(_ defaults: UserDefaults) -> AppState {
        let state = AppState(defaults: defaults)
        state.focusFile = nil
        return state
    }

    @Test func aPausedLevelGoesOnWhereItWasAlsoAfterQuitting() {
        let defaults = UserDefaults(suiteName: "paused-\(UUID().uuidString)")!
        let first = state(defaults)
        first.beginLevel("Balkar", course: "a", now: start)
        first.studySession?.timed = true
        first.startStudyTimer(.pomodoro, course: "a", now: start)
        first.pauseStudy(test: LevelTest(topic: "Balkar", questions: ["Varför?"]), now: start + 600)
        #expect(first.studySession == nil)
        #expect(!first.focus.isRunning)

        let second = state(defaults)
        second.beginLevel("Balkar", course: "a", now: start + 100_000)
        #expect(second.studySession?.timed == true)
        #expect(second.focus.isRunning)
        #expect(second.focus.elapsed(at: start + 100_000) == 600)
        #expect(second.restoredTest?.test.questions == ["Varför?"])
        #expect(second.pausedSessions.isEmpty)
    }

    @Test func timedWorkCountsTowardsTheLevel() {
        let state = state(UserDefaults(suiteName: "paused-\(UUID().uuidString)")!)
        state.beginLevel("Balkar", course: "a", now: start)
        state.studySession?.timed = true
        state.startStudyTimer(.pomodoro, course: "a", now: start)
        state.pauseStudy(now: start + 600)
        state.beginLevel("Balkar", course: "a", now: start + 9_000)
        #expect(state.studySession?.seconds == 600)
    }

    @Test func aSittingLeftWhenSnoClosesCanBePickedUp() {
        let defaults = UserDefaults(suiteName: "paused-\(UUID().uuidString)")!
        state(defaults).beginLevel("Balkar", course: "a", now: start)
        #expect(state(defaults).pausedLevel("Balkar", course: "a") != nil)
        // And it is still there if Snø is closed again before it was picked up.
        #expect(state(defaults).pausedLevel("Balkar", course: "a") != nil)
    }

    @Test func eachLevelHasItsOwnChat() {
        let state = state(UserDefaults(suiteName: "paused-\(UUID().uuidString)")!)
        state.beginLevel("Balkar", course: "a", now: start)
        let first = state.studySession?.chatKey
        state.beginLevel("Knäckning", course: "a", now: start + 60)
        #expect(state.studySession?.chatKey != first)
        #expect(first != "a")
    }

    @Test func anotherLevelLeavesThePausedOneWaiting() {
        let state = state(UserDefaults(suiteName: "paused-\(UUID().uuidString)")!)
        state.beginLevel("Balkar", course: "a", now: start)
        state.pauseStudy(now: start + 60)
        state.beginLevel("Knäckning", course: "a", now: start + 120)
        #expect(state.studySession?.topic == "Knäckning")
        #expect(state.pausedLevel("Balkar", course: "a") != nil)
    }
}
