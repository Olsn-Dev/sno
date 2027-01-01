import Synchronization
import AppKit
import Testing
@testable import Sno

@Suite struct PageSelectionTests {
    private let book = UUID(), exam = UUID()
    private let filler = String(repeating: "x ", count: 1_000)

    private var pages: [MaterialPage] {
        (1...40).map { MaterialPage(documentID: book, title: "Book", number: $0,
                                    text: ($0 == 30 ? "concept generation five step method " : "") + filler, isBook: true) }
            + (1...40).map { MaterialPage(documentID: exam, title: "Tenta", number: $0,
                                          text: "konceptgenerering femstegsmetoden " + filler, isExam: true) }
    }

    @Test func aSwedishQuestionStillReachesTheEnglishBook() {
        let chosen = Tutor.chatSelection(from: pages, question: "Förklara femstegsmetoden för konceptgenerering",
                                         extra: "concept generation method").text
        let fromBook = chosen.filter(\.isBook).map(\.number)
        // The matching page and the one after it.
        #expect(fromBook.contains(30) && fromBook.contains(31))
        #expect(chosen.filter(\.isExam).reduce(0) { $0 + $1.text.count } <= Tutor.chatLimit / 10)
        #expect(chosen.reduce(0) { $0 + $1.text.count } <= Tutor.chatLimit)
    }

    @Test func theCurrentQuestionCountsMoreThanTheEarlierOnes() {
        let pages = [MaterialPage(documentID: book, title: "B", number: 1, text: "svetsning " + filler, isBook: true),
                     MaterialPage(documentID: book, title: "B", number: 2, text: "gjutning " + filler, isBook: true)]
        let chosen = Tutor.chatSelection(from: pages, question: "gjutning", context: "svetsning", limit: 2_100).text
        #expect(chosen.map(\.number) == [2])
    }

    @Test func pagesAlreadySentAreNotSentAsNewOnes() {
        let first = Tutor.chatSelection(from: pages, question: "concept generation").text
        let more = Tutor.chatSelection(from: pages, question: "concept generation", excluding: first).text
        #expect(!more.contains { page in first.contains(page) })
    }
}

@MainActor @Suite struct ChatRoundTests {
    private final class Replies: @unchecked Sendable {
        var replies: [String]
        var prompts: [String] = []
        var web: [String] = []
        init(_ replies: [String]) { self.replies = replies }
    }

    /// A book whose pages together are too many to send at once. Each page has its own word.
    private func book(_ words: [String]) throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "book.pdf")
        var box = CGRect(x: 0, y: 0, width: 2_000, height: 2_000)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        for word in words {
            context.beginPDFPage(nil)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            let lines = [word] + Array(repeating: String(repeating: "filler words here ", count: 8), count: 110)
            (lines.joined(separator: "\n") as NSString).draw(in: box.insetBy(dx: 20, dy: 20),
                                                             withAttributes: [.font: NSFont.systemFont(ofSize: 10)])
            NSGraphicsContext.current = nil
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    private func store(_ replies: Replies) async throws -> StudyStore {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let store = try StudyStore(folder: folder)
        store.ask = { blocks, _, _ in
            if case .text(let text) = blocks.first { replies.prompts.append(text) }
            return replies.replies.removeFirst()
        }
        store.searchWeb = { prompt, _, _ in
            replies.web.append(prompt)
            return WebAnswer(text: "From the web", links: [URL(string: "https://example.com")!])
        }
        store.webSearchAllowed = { true }
        return store
    }

    private func missing(search: String = "[]", relevant: Bool = true) -> String {
        "Not there.\n===\n{\"found\": false, \"citations\": [], \"search\": \(search), \"source\": \"general\", \"relevant\": \(relevant)}"
    }

    @Test func aRelevantQuestionWithoutMaterialIsLookedUpWithOnlyTheQuestion() async throws {
        let replies = Replies([missing()])
        let store = try await store(replies)
        await store.ask("What is torque?", courseKey: "a", model: .sonnet, courseName: "Mechanics")
        let answer = try #require(store.chats["a"]?.last?.answer)
        #expect(answer.source == .web && answer.links.count == 1)
        #expect(replies.web == ["Course: Mechanics\nQuestion: What is torque?"])
    }

    private func followUp(_ question: String) -> String {
        "Not there.\n===\n{\"found\": false, \"citations\": [], \"search\": [], \"source\": \"general\", \"relevant\": true, \"question\": \"\(question)\"}"
    }

    @Test func aFollowUpIsLookedUpAsAQuestionOfItsOwn() async throws {
        let offer = String(repeating: "Long answer. ", count: 200) + "Shall I look up concept scoring?"
        let replies = Replies(["\(offer)\n===\n{\"found\": true}", followUp("How does concept scoring work?")])
        let store = try await store(replies)
        await store.ask("What is a concept?", courseKey: "a", model: .sonnet, courseName: "Design")
        await store.ask("okej visst", courseKey: "a", model: .sonnet, courseName: "Design")
        // The offer comes last in the answer, and is what the student said yes to.
        #expect(replies.prompts[1].contains("Shall I look up concept scoring?"))
        #expect(!replies.prompts[0].contains("as one complete question") && replies.prompts[1].contains("as one complete question"))
        #expect(replies.web == ["Course: Design\nQuestion: How does concept scoring work?"])
    }

    @Test func aFollowUpNeverTakesTheMaterialToTheWeb() async throws {
        let replies = Replies(["Secret answer.\n===\n{\"found\": true}", followUp("What does alpha filler words here filler words here mean?")])
        let store = try await store(replies)
        try await store.add(pdfAt: book(["alpha"]), courseKey: "a", kind: .book)
        await store.ask("What is alpha?", courseKey: "a", model: .sonnet, courseName: "Design")
        await store.ask("And then?", courseKey: "a", model: .sonnet, courseName: "Design")
        #expect(replies.web == ["Course: Design\nEarlier question: What is alpha?\nQuestion: And then?"])
    }

    @Test func anUnrelatedQuestionIsNeverSearched() async throws {
        let replies = Replies([missing(relevant: false)])
        let store = try await store(replies)
        await store.ask("Who won the match?", courseKey: "a", model: .sonnet)
        #expect(replies.web.isEmpty)
    }

    private let words = ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot"]

    @Test func morePagesAreFetchedAndCanBeCited() async throws {
        let replies = Replies([
            missing(search: "[\"foxtrot\"]"),
            "Found.\n===\n{\"found\": true, \"citations\": [{\"doc\": 1, \"page\": 6, \"quote\": \"filler words here filler\"}]}",
        ])
        let store = try await store(replies)
        try await store.add(pdfAt: book(words), courseKey: "a", kind: .book)
        await store.ask("alpha", courseKey: "a", model: .sonnet)
        let turn = try #require(store.chats["a"]?.last)
        #expect(replies.prompts.count == 2)
        #expect(!replies.prompts[0].contains("foxtrot") && replies.prompts[1].contains("foxtrot"))
        #expect(turn.answer?.citations.map(\.page) == [6])
        #expect(turn.sentPages > 1 && turn.sentPages <= turn.totalPages)
    }

    @Test func thereAreAtMostTwoMoreRounds() async throws {
        let asking = ["bravo", "charlie", "delta", "echo"].map { missing(search: "[\"\($0)\"]", relevant: false) }
        let replies = Replies(asking)
        let store = try await store(replies)
        try await store.add(pdfAt: book(words + words + words), courseKey: "a", kind: .book)
        await store.ask("alpha", courseKey: "a", model: .sonnet)
        #expect(replies.prompts.count == 3)
        #expect(replies.prompts.last?.contains("No more pages can be fetched") == true)
    }

    @Test func geminiLinksAreOnlyItsSearchRedirects() {
        let web = WebAnswer.fromGemini("Text https://vertexaisearch.cloud.google.com/abc and https://evil.example/x")
        #expect(web.links.map { $0.host() } == [WebAnswer.geminiHost])
        #expect(!web.text.contains("vertexaisearch"))
    }

    @Test func aDashOrAMarkdownLinkDoesNotOutliveItsAddress() {
        let address = "https://vertexaisearch.cloud.google.com/grounding-api-redirect/AbC_d-e=="
        #expect(WebAnswer.fromGemini("The unit is the newton-metre (N·m) — \(address)").text == "The unit is the newton-metre (N·m)")
        #expect(WebAnswer.fromGemini("See [the SI brochure](\(address)).").text == "See the SI brochure.")
    }

    @Test func clearingALevelKeepsTheDaysTopicsAndTheLastOneTicksIt() async throws {
        let verdicts = Array(repeating: "=== bedömning\nstjärnor: 5\nOk.", count: 5).joined(separator: "\n")
        let store = try await store(Replies([verdicts]))
        try await store.add(pdfAt: book(["momentum exam"]), courseKey: "a", kind: .exam)
        let id = try #require(store.documents.first?.id)
        store.save(ExamExtraction(maxPoints: 30, tasks: ["One", "Two", "Three"].enumerated().map {
            ExamTask(number: "\($0.offset + 1)", title: $0.element, topic: $0.element, points: 5, page: 1, quote: "momentum")
        }, rejected: 0), wasCut: false, of: id)
        let exam = Date.now.addingTimeInterval(14 * 86_400)
        store.update("a") { $0.examDate = exam }
        store.logPlan("a", exam: exam)
        let topics = try #require(store.today("a", exam: exam)?.topics)
        try #require(topics.count == 2)
        func level(_ topic: String) -> StudySession {
            StudySession(courseKey: "a", topics: [topic], isRehearsal: false, topic: topic, startedAt: .now, isLevel: true)
        }
        #expect(!store.countsAsDay(level(topics[1]), exam: exam))

        store.tests["a"] = LevelTest(topic: topics[0], questions: Array(repeating: "?", count: 5))
        await store.gradeTest(courseKey: "a", answers: Array(repeating: "svar", count: 5), model: .sonnet)
        store.logPlan("a", exam: exam)
        #expect(store.today("a", exam: exam)?.topics == topics)
        #expect(store.countsAsDay(level(topics[1]), exam: exam))
        #expect(store.today("a", exam: exam)?.done == false)
    }

    @Test func theLevelTestSeesTheBookBesideTheExams() async throws {
        let store = try await store(Replies([]))
        try await store.add(pdfAt: book(["momentum"]), courseKey: "a", kind: .book)
        try await store.add(pdfAt: book(["momentum exam"]), courseKey: "a", kind: .exam)
        let material = await store.levelMaterial("a", about: "momentum")
        #expect(material.contains("file=\"book\""))
    }

    @Test func switchedOffThereIsNoSearch() async throws {
        let replies = Replies([missing()])
        let store = try await store(replies)
        store.webSearchAllowed = { false }
        await store.ask("What is torque?", courseKey: "a", model: .sonnet)
        #expect(replies.web.isEmpty)
        #expect(store.chats["a"]?.last?.answer?.source == .general)
    }
}

@Suite struct WebToolTests {
    private func event(_ tools: [String]) -> [String: Any] {
        ["type": "system", "subtype": "init", "apiKeySource": "none", "tools": tools, "mcp_servers": [Any]()]
    }

    @Test func claudeGetsNoOtherToolThanTheSearch() throws {
        #expect(try ClaudeCLI.checkSession(event(["WebSearch"]), allowing: ClaudeCLI.webTools))
        #expect(throws: ClaudeCLI.Failure.unsafeSession("tools")) { try ClaudeCLI.checkSession(event(["WebSearch"])) }
        #expect(throws: ClaudeCLI.Failure.unsafeSession("tools")) {
            try ClaudeCLI.checkSession(event(["WebSearch", "Bash"]), allowing: ClaudeCLI.webTools)
        }
    }

    @Test func geminiGetsNoOtherToolThanTheSearch() throws {
        func call(_ name: String) -> Data {
            Data(#"{"jsonrpc":"2.0","method":"session/update","params":{"update":{"sessionUpdate":"tool_call","name":"\#(name)","kind":"search"}}}"#.utf8)
        }
        var web = ACPSession(folder: "/tmp/x", model: "", blocks: [], web: true)
        _ = try web.receive(call("search_web"))
        #expect(throws: AntigravityCLI.Failure.unsafeSession) { try web.receive(call("grep_search")) }
        var plain = ACPSession(folder: "/tmp/x", model: "", blocks: [])
        #expect(throws: AntigravityCLI.Failure.unsafeSession) { try plain.receive(call("search_web")) }
    }

    @Test func theHookLetsOnlyTheSearchThrough() async throws {
        let hooks = try #require(AntigravityCLI.files(system: "", web: true)[".agents/hooks.json"])
        let parsed = try #require(try JSONSerialization.jsonObject(with: Data(hooks.utf8)) as? [String: [String: [[String: Any]]]])
        let handlers = try #require(parsed["sno-no-tools"]?["PreToolUse"]?.first?["hooks"] as? [[String: String]])
        let command = try #require(handlers.first?["command"])
        func decision(_ input: String) async throws -> String? {
            let output = try await CLIProcess.run(URL(filePath: "/bin/sh"), ["-c", command], input: Data(input.utf8))
            return (try JSONSerialization.jsonObject(with: output) as? [String: Any])?["decision"] as? String
        }
        // The shape the program sends, with the keys in order.
        #expect(try await decision(#"{"toolCall":{"args":{"query":"q"},"id":"1","name":"search_web"},"transcriptPath":"/t"}"#) == "allow")
        #expect(try await decision(#"{"toolCall":{"args":{"name":"search_web"},"id":"1","name":"run_command"},"transcriptPath":"/t"}"#) == "deny")
        #expect(try await decision("{}") == "deny")
    }
}

@MainActor @Suite struct GuideAndLevelTests {
    private func store() throws -> StudyStore {
        try StudyStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
    }

    @Test func theStandingCountsClearedLevelsAndStars() async throws {
        let store = try store()
        store.ask = { _, _, _ in (1...5).map { _ in "=== bedömning\nstjärnor: 4\nOk." }.joined(separator: "\n") }
        store.tests["a"] = LevelTest(topic: "Moment", questions: Array(repeating: "?", count: 5))
        await store.gradeTest(courseKey: "a", answers: Array(repeating: "svar", count: 5), model: .sonnet)
        let standing = store.standing("a", name: "Mekanik", exam: Date.now.addingTimeInterval(10 * 86_400))
        #expect(standing.cleared == 1 && standing.levels == 1)
        #expect(standing.stars == 4)
        #expect(standing.daysLeft == 10)
        #expect(store.standing("b", name: "Tom", exam: nil) == CourseStanding(id: "b", name: "Tom", cleared: 0, levels: 0,
                                                                              stars: nil, daysLeft: nil, missed: 0))
    }

    @Test func aWishThatItIsTooMuchGivesFewerLevelsAndCanBeUndone() async throws {
        let store = try store()
        let exam = Date.now.addingTimeInterval(20 * 86_400)
        store.update("a") { study in
            study.minutesPerDay = 135
            for n in 1...6 { study.record(topic: "T\(n)", score: 0.5) }
        }
        #expect(store.levelsPerDay("a", exam: exam) == 3)
        store.ask = { _, _, _ in #"{"reply": "Då tar vi det lugnare.", "courses": [{"number": 1, "levels_per_day": 2}]}"# }
        await store.tellSnow("för mycket", courses: [.init(key: "a", name: "Mekanik", exam: exam)], model: .sonnet)
        #expect(store.levelsPerDay("a", exam: exam) == 2)
        #expect(store.study("a").minutesPerDay == 90)
        #expect(store.planTalk.last?.text.contains("2 nivåer per gång") == true)
        store.undoPlanTalk()
        #expect(store.levelsPerDay("a", exam: exam) == 3 && store.study("a").minutesPerDay == 135)
    }

    @Test func aWishCanGiveEveryCourseAFreeWeekday() async throws {
        let store = try store()
        let exam = Date.now.addingTimeInterval(20 * 86_400)
        for key in ["a", "b"] { store.update(key) { $0.record(topic: "T", score: 0.5) } }
        store.ask = { _, _, _ in #"{"reply": "Ok.", "commands": [{"do":"rest_weekday","weekday":"sunday"}]}"# }
        await store.tellSnow("inget plugg på söndagar", courses: [.init(key: "a", name: "A", exam: exam),
                             .init(key: "b", name: "B", exam: exam)], model: .sonnet)
        #expect(store.study("a").plan.restWeekdays == [1] && store.study("b").plan.restWeekdays == [1])
    }

    @Test func coursesCanTakeTurnsAndTheWeekGetsLighter() async throws {
        let store = try store()
        let exam = Date.now.addingTimeInterval(30 * 86_400)
        for key in ["a", "b"] {
            store.update(key) { study in
                study.minutesPerDay = 45
                for n in 1...5 { study.record(topic: "\(key)\(n)", score: 0.5) }
            }
        }
        let courses = [PlanTalk.Course(key: "a", name: "A", exam: exam), .init(key: "b", name: "B", exam: exam)]
        let before = courses.reduce(0) { $0 + store.week($1.key, exam: exam).levels }
        store.ask = { _, _, _ in
            #"{"reply": "Ok.", "courses": [{"number": 1, "weekdays": ["monday","thursday"], "levels_per_day": 2},"#
                + #" {"number": 2, "weekdays": ["tuesday","friday"], "levels_per_day": 2}]}"#
        }
        await store.tellSnow("det är orimligt mycket", courses: courses, model: .sonnet)
        #expect(store.study("a").plan.restWeekdays == [1, 3, 4, 6, 7])
        #expect(courses.reduce(0) { $0 + store.week($1.key, exam: exam).levels } < before)
        // Every level still comes up before the exam.
        for key in ["a", "b"] {
            #expect(Set(store.plan(for: key, exam: exam).flatMap(\.topics)).count == 5)
        }
        store.undoPlanTalk()
        #expect(store.study("a").plan.restWeekdays.isEmpty && store.study("b").minutesPerDay == 45)
    }

    @Test func aWeekThatCannotFitDoesNotRaiseTheLevelsForNothing() async throws {
        let store = try store()
        let calendar = Swedish.calendar
        let exam = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: .now))!
        store.update("a") { study in
            study.minutesPerDay = 90
            for n in 1...6 { study.record(topic: "T\(n)", score: 0.5) }
        }
        // A weekday that does not come before the exam.
        let late = PlanTalk.weekdays[calendar.component(.weekday, from: calendar.date(byAdding: .day, value: 3, to: .now)!) - 1]
        store.ask = { _, _, _ in
            #"{"reply": "Ok.", "courses": [{"number": 1, "weekdays": [""# + late + #""], "levels_per_day": 1}]}"#
        }
        await store.tellSnow("för mycket", courses: [.init(key: "a", name: "A", exam: exam)], model: .sonnet)
        #expect(store.study("a").minutesPerDay == 45)
        #expect(store.planTalk.last?.text.contains("före tentan") == true)
    }

    @Test func aReplyThatCannotBeReadChangesNothing() async throws {
        let store = try store()
        let exam = Date.now.addingTimeInterval(20 * 86_400)
        store.update("a") { $0.record(topic: "T", score: 0.5) }
        store.ask = { _, _, _ in "Jag vet inte." }
        await store.tellSnow("hej", courses: [.init(key: "a", name: "A", exam: exam)], model: .sonnet)
        #expect(store.planTalkBefore.isEmpty)
        #expect(store.problem("*", "talk") != nil)
    }

    @Test func typedCommandsAreReadWithAndWithoutSwedishLetters() {
        #expect(GuideState.command(in: "/genomgång").mode == "genomgang")
        #expect(GuideState.command(in: "/quiz om kraft").mode == "quiz")
        #expect(GuideState.command(in: "/motstånd strängt").resistance == .strict)
        #expect(GuideState.command(in: "/motstand mjukt").resistance == .soft)
        #expect(GuideState.command(in: "vad är /quiz?").mode == nil)
    }

    @Test func startingTheGuideSendsTheFirstLineAndReadsWhenTheStudentIsReady() async throws {
        let store = try store()
        store.ask = { _, _, _ in "Första frågan?\n===\n{\"ready\": true}" }
        await store.startGuide(courseKey: "a", model: .sonnet, resistance: .normal, topic: "Moment")
        let turn = try #require(store.chats["a"]?.last)
        #expect(turn.guided && turn.ready)
        #expect(turn.question == String(localized: "Nu kör vi!"))
        #expect(turn.answer?.text == "Första frågan?")
    }

    private func gradingReply(_ verdicts: [String]) -> String {
        verdicts.map { "=== bedömning\nresultat: \($0)\nOk." }.joined(separator: "\n")
    }

    @Test(arguments: [(["rätt", "rätt", "rätt", "rätt", "fel"], true), (["rätt", "rätt", "rätt", "fel", "fel"], false)])
    func fourRightOfFiveClearsTheLevel(_ verdicts: [String], passes: Bool) async throws {
        let store = try store()
        let reply = verdicts.map { "=== bedömning\nstjärnor: \($0 == "rätt" ? 5 : 1)\nOk." }.joined(separator: "\n")
        store.tests["a"] = LevelTest(topic: "Moment", questions: Array(repeating: "?", count: 5))
        store.ask = { _, _, _ in reply }
        await store.gradeTest(courseKey: "a", answers: Array(repeating: "svar", count: 5), model: .sonnet)
        #expect(store.tests["a"]?.passed == passes)
        #expect(store.isPassed("a", "moment") == passes)
    }

    @Test func theTestKeepsToTheStepsOfTheLevel() {
        let planned = LevelTest.questionPrompt(topic: "Moment", material: "", steps: ["Hävarm", "Jämvikt"])
        #expect(planned.contains("Ask only about what these steps cover:\n- Hävarm\n- Jämvikt"))
        #expect(!LevelTest.questionPrompt(topic: "Moment", material: "").contains("steps"))
    }

    @Test func theMissedQuestionsArePractisedInTheChat() async throws {
        let store = try store()
        var test = LevelTest(topic: "Moment", questions: ["q1", "q2", "q3", "q4", "q5"])
        test.results = [5, 2, 5, 3, 1].map { LevelTest.Result(verdict: "", feedback: "f\($0)", stars: $0) }
        store.tests["a"] = test
        let asked = Mutex("")
        store.ask = { _, system, _ in asked.withLock { $0 = system }; return "Vi börjar." }
        await store.practiseMissed(courseKey: "a", model: .sonnet, resistance: .normal)
        let system = asked.withLock { $0 }
        #expect(system.contains("Fråga: q2") && system.contains("Fråga: q4") && system.contains("Fråga: q5"))
        #expect(!system.contains("Fråga: q1"))
        #expect(store.guides["a"]?.recapLeft == 8)
        #expect(store.chats["a"]?.last?.guided == true)
    }

    @Test func aCutOffGradingGivesNoResult() {
        #expect(LevelTest.results(from: gradingReply(["rätt", "rätt"]), count: 5) == nil)
    }

    @Test func dataSavedBeforeThePathStillOpens() throws {
        let old = try JSONDecoder().decode(CourseStudy.self, from: Data(#"{"minutesPerDay": 45}"#.utf8))
        #expect(old.levels.isEmpty && old.passed.isEmpty && old.minutesPerDay == 45)
    }

    @Test func aSecondLevelTheSameDayGetsItsOwnTopic() {
        let state = AppState()
        state.beginLevel("Krav", course: "a")
        state.beginLevel("Val", course: "a")
        #expect(state.studySession?.topic == "Val")
        #expect(state.studySession?.isLevel == true)
    }

    @Test func wholeHoursAreRounded() {
        #expect(Hours.text(3.8, whole: true) == "4")
        #expect(Hours.text(3.8, whole: false) == "3,8")
    }
}
