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
}
