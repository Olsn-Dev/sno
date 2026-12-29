import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct GameTests {
    private func store() throws -> StudyStore {
        try StudyStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
    }

    private let now = Date.now
    private var exam: Date { Swedish.calendar.date(byAdding: .day, value: 10, to: now)! }

    private func course(_ store: StudyStore) {
        store.update("a") {
            for topic in ["A", "B", "C", "D"] { $0.record(topic: topic, score: 0) }
            $0.minutesPerDay = 90
            $0.planReady = true
        }
    }

    @Test func todaysLevelsAreNextInLineOnThePath() throws {
        let store = try store()
        course(store)
        store.update("a") { $0.levels = ["D", "C", "B", "A"] }
        let today = try #require(store.today("a", exam: exam))
        #expect(store.todayLevels(today, exam: exam).map(\.number) == [1, 2])
    }

    @Test func aClearedLevelKeepsItsPlace() throws {
        let store = try store()
        course(store)
        store.update("a") {
            $0.levels = ["A", "B", "C", "D"]
            $0.passed["c"] = now.addingTimeInterval(-3 * 86_400)
        }
        #expect(store.levels(for: "a", exam: exam)[2] == "C")
    }

    @Test func theDayIsTickedOffOnlyWhenEveryLevelIsClearedButOneLevelCountsForTheRank() throws {
        let store = try store()
        course(store)
        store.logPlan("a", exam: exam)
        let topics = try #require(store.today("a", exam: exam)).topics
        store.update("a") {
            $0.tested = now
            $0.passed[topics[0].lowercased()] = now
        }
        store.meetGoalIfCleared("a", exam: exam)
        #expect(store.goalDays == 1)
        #expect(!store.isDone("a", now))

        store.update("a") { for topic in topics { $0.passed[topic.lowercased()] = now } }
        store.meetGoalIfCleared("a", exam: exam)
        store.meetGoalIfCleared("a", exam: exam)
        #expect(store.goalDays == 1)
        #expect(store.isDone("a", now))
        store.deleteAll(courseKey: "a")
        #expect(store.goalDays == 1)
    }

    @Test func theStreakSkipsRestDaysAndWaitsForToday() throws {
        let store = try store()
        let today = Swedish.calendar.startOfDay(for: now)
        func day(_ back: Int) -> Date { Swedish.calendar.date(byAdding: .day, value: -back, to: today)! }
        // Four days back was missed, two days back was a rest day.
        store.update("a") {
            $0.days = [4, 3, 1, 0].map { StudyDayLog(date: day($0), topics: ["A"]) }
            $0.goals = [day(3), day(1)]
        }
        #expect(store.streak(["a"]) == 2)
        store.meetGoal("a")
        #expect(store.streak(["a"]) == 3)
    }

    @Test func starsAndRanksFollowTheResults() {
        #expect([0.8, 0.9, 1].map { Stars.of($0) } == [1, 2, 3])
        #expect([0, 3, 9, 50].map(Rank.of) == [.flake, .ball, .ball, .summit])
    }
}
