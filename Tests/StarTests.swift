import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct StarTests {
    private func reply(_ stars: [String]) -> String {
        stars.map { "=== bedömning\nstjärnor: \($0)\nBra: formeln.\nSaknades: enheten." }.joined(separator: "\n")
    }

    @Test func exactlyFourInFivePasses() throws {
        let results = try #require(LevelTest.ratings(from: reply(["3", "4 av 5", "★★★★☆", "4", "5"]),
                                                     answers: Array(repeating: "svar", count: 5)))
        var test = LevelTest(topic: "A", questions: Array(repeating: "?", count: 5))
        test.results = results
        #expect(results.map(\.rating) == [3, 4, 4, 4, 5])
        #expect(test.passed)
    }

    @Test func nothingWrittenIsNoStars() {
        #expect(LevelTest.ratings(from: reply(["5", "5"]), answers: ["svar", " "])?.map(\.rating) == [5, 0])
        #expect(LevelTest.ratings(from: reply(["5"]), answers: ["a", "b"]) == nil)
    }

    @Test func aTestSavedBeforeStarsStillOpens() throws {
        let old = #"{"verdict":"delvis","feedback":"x"}"#
        #expect(try JSONDecoder().decode(LevelTest.Result.self, from: Data(old.utf8)).rating == 3)
    }

    @Test func oneClearedLevelInOneCourseIsEnoughForTheStreak() throws {
        let store = try StudyStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString))
        let today = Swedish.calendar.startOfDay(for: .now)
        for key in ["a", "b"] { store.update(key) { $0.days = [StudyDayLog(date: today, topics: ["A", "B"])] } }
        #expect(store.streak(["a", "b"]) == 0)
        store.update("a") { $0.levelDays = [.now] }
        #expect(store.streak(["a", "b"]) == 1)
    }

    @Test func slowLevelsGiveFewerADayButEveryTopicStillFits() {
        let topics = ["A", "B", "C", "D"].map { PlanTopic(name: $0, weight: 1, mastery: nil) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func perDay(days: Double, pace: Int) -> Int {
            StudyPlan.make(topics: topics, from: now, exam: now.addingTimeInterval(days * 86_400),
                           minutesPerDay: 135, minutesPerLevel: pace).first?.topics.count ?? 0
        }
        #expect(perDay(days: 10, pace: 45) == 3)
        #expect(perDay(days: 10, pace: 120) == 1)
        #expect(perDay(days: 3, pace: 120) == 2)
        // Cleared topics need no place of their own.
        #expect(StudyPlan.make(topics: topics, from: now, exam: now.addingTimeInterval(3 * 86_400), minutesPerDay: 135,
                               minutesPerLevel: 120, open: 1).first?.topics.count == 1)
    }
}
