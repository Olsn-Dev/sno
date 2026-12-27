import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct SavedChatTests {
    private func folder() -> URL {
        URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    private var answered: ChatTurn {
        var turn = ChatTurn(question: "Vad är moment?")
        turn.answer = TutorAnswer(text: "Kraft gånger hävarm.", found: true,
                                  citations: [Citation(documentID: UUID(), title: "Bok", page: 3, quote: "moment")], rejected: 0)
        return turn
    }

    @Test func theChatIsThereAfterARestartWithoutTheUnansweredQuestion() throws {
        let folder = folder()
        let store = try StudyStore(folder: folder)
        let turn = answered
        store.chats["a"] = [turn, ChatTurn(question: "Och sedan?")]
        store.guides["a"] = GuideState(start: 1, mode: "quiz")

        let again = try StudyStore(folder: folder)
        #expect(again.chats["a"] == [turn])
        #expect(again.guides["a"] == GuideState(start: 1, mode: "quiz"))
    }

    @Test func aNewChatAndARemovedCourseLeaveNothing() throws {
        let folder = folder()
        let store = try StudyStore(folder: folder)
        store.chats["a"] = [answered]
        store.chats["b"] = [answered]
        store.clearChat("a")
        store.deleteAll(courseKey: "b")

        let again = try StudyStore(folder: folder)
        #expect(again.chats.isEmpty)
    }

    @Test func aStoppedQuestionStaysStopped() async throws {
        let store = try StudyStore(folder: folder())
        store.ask = { _, _, _ in
            try await Task.sleep(for: .seconds(30))
            return "Too late"
        }
        store.runChat("a") { await store.ask("What is torque?", courseKey: "a", model: .sonnet) }
        while store.chats["a"] == nil { await Task.yield() }
        let task = store.chatTasks["a"]
        store.stopChat("a")
        await task?.value
        let turn = try #require(store.chats["a"]?.last)
        #expect(turn.answer == nil && turn.error == String(localized: "Du stoppade svaret."))
    }

    @Test func stoppingEndsTheProgram() async throws {
        let started = Date.now
        let task = Task { try await CLIProcess.run(URL(fileURLWithPath: "/bin/sleep"), ["20"]) }
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(Date.now.timeIntervalSince(started) < 10)
    }
}

@MainActor @Suite struct MistakeAndRepetitionTests {
    private let calendar = Calendar.current

    @Test func aMistakeBecomesOneCardAndSureOnesComeFirst() {
        var study = CourseStudy()
        let now = Date.now
        study.remember(mistake: "Q1", answer: "A1", topic: "t", at: now.addingTimeInterval(-60))
        study.remember(mistake: "Q2", answer: "A2", topic: "t", sure: true, at: now)
        study.remember(mistake: "Q1", answer: "A1 again", topic: "t", at: now.addingTimeInterval(-30))
        study.remember(mistake: "", answer: "x", topic: "t")
        #expect(study.cards.count == 2)
        #expect(study.dueCards(at: now).map(\.front) == ["Q2", "Q1"])
        #expect(study.cards[0].back == "A1 again" && study.cards[0].fromMistake)
    }

    @Test func aCardIsNotPutOffPastTheExam() throws {
        let now = Date.now
        let exam = try #require(calendar.date(byAdding: .day, value: 4, to: now))
        var card = Flashcard(front: "f", back: "b", topic: "t", due: now)
        card.interval = 10
        let reviewed = card.reviewed(.good, on: now, exam: exam)
        #expect(reviewed.due == calendar.date(byAdding: .day, value: 3, to: calendar.startOfDay(for: now)))
        #expect(card.reviewed(.good, on: now).due > exam)
    }

    @Test func aClearedLevelComesBackAfterTwoWeeks() throws {
        let store = try StudyStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
        let passed = Date.now
        store.update("a") { $0.passed["moment"] = passed }
        let later = try #require(calendar.date(byAdding: .day, value: StudyStore.levelLasts, to: passed))
        #expect(!store.needsRefresh("a", "Moment", now: passed))
        #expect(store.needsRefresh("a", "Moment", now: later))
    }

    @Test func confidenceIsToldToTheGrader() {
        let prompt = LevelTest.gradingPrompt(topic: "t", questions: ["q1", "q2"], answers: ["a", "b"],
                                             sure: [.sure, nil], material: "")
        #expect(prompt.components(separatedBy: "The student was sure.").count == 2)
    }
}
