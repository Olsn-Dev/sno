import Foundation
import Testing
@testable import Sno

@Suite struct ApproachTests {
    @Test func whatIsMissingComesFirstAndWhatIsKnownLast() {
        let plan = Diagnostic.order(scores: [("A", 1), ("B", 0), ("C", 0.5)], topics: ["A", "B", "C", "D"])
        #expect(plan.order == ["B", "C", "D", "A"])
        #expect(plan.known == ["a"])
    }

    @Test func thePlanFollowsTheChosenOrder() {
        let topics = [PlanTopic(name: "Tung", weight: 10, mastery: nil), PlanTopic(name: "Lätt", weight: 1, mastery: nil)]
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let exam = now.addingTimeInterval(10 * 86_400)
        let own = StudyPlan.make(topics: topics, from: now, exam: exam, minutesPerDay: 45, order: ["Lätt", "Tung"])
        #expect(own.first?.topics == ["Lätt"])
        let usual = StudyPlan.make(topics: topics, from: now, exam: exam, minutesPerDay: 45)
        #expect(usual.first?.topics == ["Tung"])
    }

    @Test func theStepsOfALevelAreKeptAndOnlyMoveForward() {
        let first = Guide.progress(nil, steps: ["a", "b", "c"], step: 1)
        #expect(first == LevelPlan(steps: ["a", "b", "c"], done: 1))
        #expect(Guide.progress(first, steps: ["x"], step: 0) == first)
        #expect(Guide.progress(first, steps: [], step: 9)?.done == 3)
    }

    @Test func theStepsAreReadFromTheReply() {
        let reply = Guide.reply("Vad tror du?\n===\n{\"ready\": false, \"steps\": [\"Krafter\"], \"step\": 1}")
        #expect(reply.text == "Vad tror du?")
        #expect(reply.steps == ["Krafter"])
        #expect(reply.step == 1)
    }

    @Test func theOrderIsReadHoweverTheListIsWritten() {
        let names = ["Böjning", "Knäckning", "Elastisk knäckning"]
        let reply = "Här är ordningen:\n1. Böjning\n=== område: elastisk knäckning\n- Knäckning."
        #expect(StudyStore.topics(named: reply, among: names) == ["Böjning", "Elastisk knäckning", "Knäckning"])
    }

    @Test func questionsMustBelongToATopic() {
        let reply = "=== fråga\nområde: Balkar\nVad bär en balk?\n=== fråga\nområde: Annat\nNej?"
        #expect(Diagnostic.questions(from: reply, topics: ["Balkar"])?.map(\.topic) == ["Balkar"])
    }
}

@MainActor @Suite struct ApproachPlanTests {
    @Test func aClearedTopicNeitherLeadsThePlanNorMoves() throws {
        let store = try StudyStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let now = Date.now
        let exam = now.addingTimeInterval(10 * 86_400)
        store.update("k") { study in
            for topic in ["A", "B", "C"] { study.record(topic: topic, score: 0) }
            study.levels = ["A", "B", "C"]
            study.passed["a"] = now
        }
        store.setApproach("k", .easy, order: ["A", "C", "B"], exam: exam)
        #expect(store.plan(for: "k", exam: exam).first?.topics.first == "C")
        #expect(store.levels(for: "k", exam: exam) == ["A", "C", "B"])
    }

    @Test func theJudgementOfTheEvaluationIsRead() {
        let reply = "=== bedömning\nresultat: fel\n\n=== bedömning\nresultat: rätt\nBra."
        #expect(LevelTest.results(from: reply, count: 2)?.map(\.verdict) == ["fel", "rätt"])
    }
}
