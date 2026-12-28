import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct StudyTimeTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func seconds(_ state: AppState) -> Int { state.focusEntries.reduce(0) { $0 + $1.seconds } }

    @Test func workCountsButNotBreaks() {
        let state = AppState()
        state.focusFile = nil
        state.focusEntries = []
        state.studied("a", now: start)
        state.studied("a", now: start + 60)
        state.studied("a", now: start + 60 + 20 * 60)
        state.studied("a", now: start + 60 + 20 * 60 + 30)
        #expect(seconds(state) == 90)
    }

    @Test func nothingIsCountedTwiceWhileTheTimerRuns() {
        let state = AppState()
        state.focusFile = nil
        state.focusEntries = []
        state.focus.startedAt = start
        state.studied("a", now: start)
        state.studied("a", now: start + 60)
        #expect(seconds(state) == 0)
    }

    private func sitting() -> AppState {
        let state = AppState(store: .inMemory())
        state.focusFile = nil
        state.focusEntries = []
        state.studySession = StudySession(courseKey: "a", topics: ["T"], isRehearsal: false, topic: "T", startedAt: start)
        return state
    }

    @Test func aSittingUnderWayCountsAlsoWhileReading() {
        let state = sitting()
        state.tickStudy(idle: 0, now: start + 30)
        // Ten quiet minutes of reading, then a touch.
        state.tickStudy(idle: 600, now: start + 630)
        state.tickStudy(idle: 0, now: start + 660)
        state.studied("a", now: start + 660)
        #expect(seconds(state) == 660)
        #expect(state.studySession?.topic == "T")
    }

    @Test func aSittingLeftAloneIsPausedAndTheQuietTimeDoesNotCount() {
        let state = sitting()
        state.tickStudy(idle: 0, now: start + 60)
        state.tickStudy(idle: 900, now: start + 960)
        #expect(state.studySession == nil)
        #expect(state.pausedSessions.last?.idle == true)
        #expect(seconds(state) == 60)
    }

    @Test func aMacThatSleptDoesNotCountTheSleep() {
        let state = sitting()
        state.tickStudy(idle: 0, now: start + 60)
        state.tickStudy(idle: 0, now: start + 7_200)
        #expect(state.studySession == nil)
        #expect(seconds(state) == 60)
    }
}
