import Foundation
import Testing
@testable import Sno

@Suite struct RecapTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func theWeakestFromTheLastStudyDayComesBack() {
        var study = CourseStudy()
        study.record(topic: "Gammalt", score: 0, at: now - 5 * 86_400)
        study.record(topic: "Balkar", score: 0, at: now - 3 * 86_400)
        study.record(topic: "Vridning", score: 1, at: now - 3 * 86_400)
        study.record(topic: "I dag", score: 0, at: now)
        #expect(study.recap(now: now, beforeToday: true)?.topics == ["Balkar"])
        #expect(study.recap(now: now, beforeToday: false)?.topics == ["I dag"])
    }

    @Test func nothingWeakNothingToRepeat() {
        var study = CourseStudy()
        study.record(topic: "Balkar", score: 1, at: now - 86_400)
        #expect(study.recap(now: now, beforeToday: true) == nil)
    }
}
