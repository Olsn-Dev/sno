import Foundation
import Testing
@testable import Sno

@Suite struct StudentMemoryRuleTests {
    private let now = Swedish.calendar.date(from: DateComponents(year: 2027, month: 2, day: 10, hour: 12))!
    private func later(_ days: Int) -> Date { Swedish.calendar.date(byAdding: .day, value: days, to: now)! }

    private func add(_ topic: StudentFact.Topic, _ text: String, quote: String = "") -> MemoryNote {
        MemoryNote(action: .add, topic: topic, text: text, quote: quote)
    }

    private func take(_ memory: inout StudentMemory, _ notes: [MemoryNote], _ message: String, chat: String = "a",
                      at date: Date? = nil) -> [MemoryChange] {
        let listed = memory.facts.map(\.id) + memory.unsure.map(\.id)
        return memory.take(notes, message: message, listed: listed, course: "a", chat: chat, now: date ?? now)
    }

    @Test func whatTheStudentSaysIsKept() {
        var memory = StudentMemory()
        let changes = take(&memory, [add(.learning, "Vill ha räkneexempel före teori.", quote: "jag förstår bäst med räkneexempel")],
                           "Jag förstår bäst med räkneexempel, kan du börja så?")
        #expect(changes.map(\.kind) == [.added])
        #expect(memory.facts.map(\.text) == ["Vill ha räkneexempel före teori"])
    }

    /// Words the student never wrote come from the material or from nowhere.
    @Test func aQuoteThatIsNotInTheMessageKeepsNothing() {
        var memory = StudentMemory()
        #expect(take(&memory, [add(.goal, "Siktar på en femma", quote: "jag siktar på en femma")], "Vad är en balk?").isEmpty)
        #expect(memory.isEmpty)
    }

    @Test func aWrongAnswerIsNotAConfession() {
        var memory = StudentMemory()
        let note = add(.trouble, "Blandar ihop tecken i momentjämvikt", quote: "momentet blir minus 5")
        #expect(take(&memory, [note], "momentet blir minus 5 kNm").isEmpty)
        #expect(memory.facts.isEmpty && memory.unsure.count == 1)
    }

    @Test func aTroubleCountsOnlyWhenItComesBackInAnotherSitting() {
        var memory = StudentMemory()
        let note = add(.trouble, "Glömmer enheter i svaret")
        for _ in 0..<5 { #expect(take(&memory, [note], "12").isEmpty) }
        #expect(memory.facts.isEmpty)
        #expect(take(&memory, [MemoryNote(action: .seen, number: 1)], "7", at: later(1)).map(\.kind) == [.added])
        #expect(memory.facts.count == 1 && memory.unsure.isEmpty)
    }

    @Test func twiceIsNotEnoughEvenOnTwoDays() {
        var memory = StudentMemory()
        _ = take(&memory, [add(.trouble, "Glömmer enheter i svaret")], "12")
        #expect(take(&memory, [add(.trouble, "Glömmer enheter i svaret")], "12", at: later(1)).isEmpty)
        #expect(memory.facts.isEmpty)
    }

    @Test func privateThingsNeedTheStudentsRequest() {
        var memory = StudentMemory()
        let note = add(.studies, "Har dyslexi och extra skrivtid", quote: "jag har dyslexi")
        #expect(take(&memory, [note], "jag har dyslexi så det går långsamt").isEmpty)
        #expect(take(&memory, [note], "Kom ihåg att jag har dyslexi").count == 1)
    }

    @Test func nothingToSignInWithIsKeptEvenWhenAsked() {
        var memory = StudentMemory()
        for text in ["Lösenord: hemligt", "Nås på namn@example.com", "Telefon 070 123 45 67", "Se https://example.com"] {
            #expect(take(&memory, [add(.wishes, text, quote: "kom ihåg att")], "kom ihåg att \(text)").isEmpty)
        }
        #expect(memory.isEmpty)
    }

    @Test func aRemovedThingDoesNotComeBackByItself() throws {
        var memory = StudentMemory()
        let note = add(.goal, "Siktar på en fyra", quote: "jag siktar på en fyra")
        let change = try #require(take(&memory, [note], "jag siktar på en fyra").first)
        memory.undo(change)
        #expect(memory.facts.isEmpty)
        #expect(take(&memory, [note], "som sagt, jag siktar på en fyra").isEmpty)
        #expect(take(&memory, [note], "kom ihåg att jag siktar på en fyra").count == 1)
    }

    @Test func theOppositeReplacesWhatStoodThere() throws {
        var memory = StudentMemory()
        _ = take(&memory, [add(.learning, "Räkneexempel före teori", quote: "jag vill ha räkneexempel före teori")], "jag vill ha räkneexempel före teori")
        let change = try #require(take(&memory, [add(.learning, "Teori före räkneexempel", quote: "jag vill ha teori före räkneexempel")],
                                       "jag vill ha teori före räkneexempel").first)
        #expect(change.kind == .changed && memory.facts.map(\.text) == ["Teori före räkneexempel"])
        memory.undo(change)
        #expect(memory.facts.map(\.text) == ["Räkneexempel före teori"])
    }

    @Test func aChangedGradeIsAChange() {
        var memory = StudentMemory()
        _ = take(&memory, [add(.goal, "Siktar på betyg 4 i kursen", quote: "jag siktar på betyg 4")], "jag siktar på betyg 4")
        #expect(take(&memory, [add(.goal, "Siktar på betyg 5 i kursen", quote: "jag siktar på betyg 5")], "jag siktar på betyg 5").map(\.kind) == [.changed])
        #expect(memory.facts.count == 1)
    }

    @Test func whatTheStudentWroteIsOnlyChangedOnTheStudentsWord() {
        var memory = StudentMemory()
        memory.write("Glömmer enheter", topic: .trouble, now: now)
        #expect(take(&memory, [MemoryNote(action: .forget, number: 1)], "12 kN").isEmpty)
        #expect(take(&memory, [MemoryNote(action: .change, number: 1, text: "Glömmer tecken")], "12 kN").isEmpty)
        #expect(memory.facts.map(\.text) == ["Glömmer enheter"])
        #expect(take(&memory, [MemoryNote(action: .forget, number: 1, quote: "jag glömmer inte enheter längre")],
                     "jag glömmer inte enheter längre").map(\.kind) == [.forgotten])
    }

    @Test func theListStaysShortAndTheStudentsOwnLinesStay() {
        var memory = StudentMemory()
        let names = ["alfa", "beta", "gamma", "delta", "epsilon", "zeta", "theta", "iota", "kappa", "lambda"]
        for name in names { memory.write("Kan \(name)", topic: .strength, now: now) }
        for (index, name) in (names + names.map { $0 + "x" }).enumerated() {
            let text = "Siktar mot \(String(name.reversed()))"
            _ = take(&memory, [add(.goal, text, quote: text)], text, at: later(index))
        }
        #expect(memory.facts.count == StudentMemory.limit)
        #expect(memory.facts.count(where: \.byStudent) == names.count)
        memory.facts = memory.facts.filter(\.byStudent) + (0..<10).map { StudentFact(topic: .goal, text: "x\($0)", byStudent: true) }
        let written = memory.write("Ett till", topic: .goal)
        #expect(!written)
        #expect(take(&memory, [add(.goal, "Siktar högre", quote: "jag siktar högre")], "jag siktar högre").isEmpty)
    }

    @Test func whatHasPassedGoes() {
        var memory = StudentMemory()
        memory.facts = [StudentFact(topic: .goal, text: "Omtenta i mars", added: now, confirmed: now, until: later(5)),
                        StudentFact(topic: .trouble, text: "Glömmer tecken", added: now, confirmed: now),
                        StudentFact(topic: .trouble, text: "Egen rad", byStudent: true, added: now, confirmed: now)]
        memory.prune(now: later(5))
        #expect(memory.facts.count == 3)
        memory.prune(now: later(91))
        #expect(memory.facts.map(\.text) == ["Egen rad"])
    }

    @Test func aFactForOneCourseIsOnlySentThere() {
        var memory = StudentMemory()
        memory.facts = [StudentFact(topic: .goal, text: "Bara i A", course: "a"), StudentFact(topic: .habits, text: "Överallt")]
        #expect(MemoryNotes.rules(memory, course: "a").listed.count == 2)
        let other = MemoryNotes.rules(memory, course: "b")
        #expect(other.listed == [memory.facts[1].id] && !other.text.contains("Bara i A"))
        memory.forget(course: "a")
        #expect(memory.facts.count == 1)
    }

    @Test func aBrokenNoteNeverHarmsTheAnswer() {
        let answer = "Svar\n===\n{\"found\": true, \"citations\": []}"
        for tail in ["", "\n+++\n[{\"do\": ", "\n+++\nhej", "\n+++\n[{\"do\": \"explode\"}, 7]"] {
            let parts = MemoryNotes.split(answer + tail)
            #expect(parts.reply == answer && parts.notes.isEmpty)
        }
        let good = MemoryNotes.split(answer + "\n+++\n[{\"do\": \"seen\", \"n\": 2}]")
        #expect(good.reply == answer && good.notes == [MemoryNote(action: .seen, number: 2)])
        let turned = MemoryNotes.split("Svar\n+++\n[{\"do\": \"seen\", \"n\": 1}]\n===\n{\"found\": true}")
        #expect(turned.reply == "Svar\n===\n{\"found\": true}" && turned.notes.count == 1)
    }

    @Test func theWebSearchGetsNothingFromTheList() {
        let facts = [StudentFact(topic: .studies, text: "Läser maskinteknik i Uppsala")]
        #expect(MemoryNotes.leaks("Vad är en balk för den som läser maskinteknik i Uppsala?", facts: facts, own: ["Vad är en balk?"]))
        #expect(!MemoryNotes.leaks("Vad är en balk?", facts: facts, own: []))
        #expect(!MemoryNotes.leaks("Jag läser maskinteknik i Uppsala", facts: facts, own: ["jag läser maskinteknik i uppsala"]))
    }
}

@MainActor @Suite struct StudentMemoryChatTests {
    private final class Sent: @unchecked Sendable { var systems: [String] = [] }
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    private func store(on: Bool = true, _ reply: String, _ sent: Sent = Sent()) throws -> StudyStore {
        let store = try StudyStore(folder: folder)
        store.knowsStudent = { on }
        store.webSearchAllowed = { false }
        store.ask = { _, system, _ in
            sent.systems.append(system)
            return reply
        }
        return store
    }

    private let answer = "Bra.\n===\n{\"found\": true, \"citations\": []}\n+++\n"
        + "[{\"do\": \"add\", \"topic\": \"habits\", \"text\": \"Jobbar på tisdagar\", \"quote\": \"jag jobbar på tisdagar\"}]"

    @Test func theChatRemembersAcrossCoursesAndStarts() async throws {
        let sent = Sent()
        let store = try store(answer, sent)
        await store.ask("Hej, jag jobbar på tisdagar", courseKey: "a", model: .sonnet)
        let turn = try #require(store.chats["a"]?.last)
        #expect(turn.answer?.text == "Bra." && turn.memory.map(\.kind) == [.added])
        await store.ask("Vad är en balk?", courseKey: "b", model: .sonnet)
        #expect(!sent.systems[0].contains("Jobbar på tisdagar") && sent.systems[1].contains("Jobbar på tisdagar"))
        let again = try StudyStore(folder: folder)
        #expect(again.student.facts.map(\.text) == ["Jobbar på tisdagar"])
        #expect(again.chats["a"]?.last?.memory == turn.memory)
        again.undoMemory(turn.memory[0], in: "a")
        #expect(again.student.facts.isEmpty && again.chats["a"]?.last?.memory.first?.undone == true)
    }

    @Test func switchedOffNothingIsSentOrSaved() async throws {
        let sent = Sent()
        let store = try store(on: false, answer, sent)
        store.changeStudent { _ = $0.write("Vill ha korta svar", topic: .wishes) }
        await store.ask("Hej, jag jobbar på tisdagar", courseKey: "a", model: .sonnet)
        #expect(!sent.systems[0].contains("Vill ha korta svar") && !sent.systems[0].contains("+++"))
        #expect(store.student.facts.count == 1 && store.chats["a"]?.last?.memory.isEmpty == true)
    }

    @Test func guidedLearningKnowsButItsExamsDoNot() async throws {
        let sent = Sent()
        let store = try store("Fråga?\n===\n{\"ready\": false}", sent)
        store.changeStudent { _ = $0.write("Vill ha korta svar", topic: .wishes) }
        store.guides["a"] = GuideState(start: 0)
        for message in ["Hej", "/prov", "/granska min text"] {
            await store.guide(message, courseKey: "a", model: .sonnet, resistance: .normal, topic: "Balkar")
        }
        #expect(sent.systems.map { $0.contains("Vill ha korta svar") } == [true, false, false])
    }

    @Test func testsNeverSeeTheList() async throws {
        let sent = Sent()
        let store = try store("", sent)
        store.changeStudent { _ = $0.write("Siktar på en trea", topic: .goal) }
        await store.startTest(courseKey: "a", topic: "Balkar", model: .sonnet)
        #expect(!sent.systems.isEmpty && !sent.systems.contains { $0.contains("Siktar på en trea") || $0.contains("About the student") })
    }

    @Test func anUnreadableListIsLeftAlone() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "student.json")
        try Data("trasig".utf8).write(to: file)
        let store = try StudyStore(folder: folder)
        store.changeStudent { _ = $0.write("Ny rad", topic: .goal) }
        #expect(try String(contentsOf: file, encoding: .utf8) == "trasig")
    }

    @Test func aRemovedCourseTakesItsFactsAlong() throws {
        let store = try store("")
        store.changeStudent { $0.facts = [StudentFact(topic: .goal, text: "A", course: "a"), StudentFact(topic: .goal, text: "B")] }
        store.deleteAll(courseKey: "a")
        #expect(store.student.facts.map(\.text) == ["B"])
    }

    @Test func aYesToOneCompanyIsNotAYesToAnother() {
        #expect(!StudentMemory.isOn(nil, for: .claude))
        #expect(StudentMemory.isOn(AIProvider.claude.rawValue, for: .claude))
        #expect(!StudentMemory.isOn(AIProvider.claude.rawValue, for: .antigravity))
        #expect(!Backup.settingKeys.contains(StudentMemory.key))
    }
}

@Suite struct ManyQuestionsTests {
    /// Each waits for its program. With shared threads they once locked each other out for good.
    @Test(.timeLimit(.minutes(1))) func manyAtOnceAllGetAnAnswer() async throws {
        let input = Data("hej".utf8)
        let answers = try await withThrowingTaskGroup(of: Data.self) { group in
            for _ in 0..<40 {
                group.addTask { try await CLIProcess.run(URL(filePath: "/bin/cat"), [], input: input) }
            }
            return try await group.reduce(into: [Data]()) { $0.append($1) }
        }
        #expect(answers == Array(repeating: input, count: 40))
    }
}
