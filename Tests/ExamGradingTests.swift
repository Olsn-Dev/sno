import AppKit
import Testing
@testable import Sno

@Suite struct ExamGradingLogicTests {
    private func task(_ number: String, page: Int, points: Double? = 2) -> ExamTask {
        ExamTask(number: number, title: "", topic: "T", points: points, page: page, quote: "Uppgift \(number)")
    }

    @Test func headingsAreOnlyNumbersTheExamHas() {
        let lines = ["Uppgift 2c", "10 kN, L = 2 m", "3) Lösning", "2 m/s", "1b.", "Uppgift 9", "1 b·h²", "2 h = 3"]
        let found = ExamGrading.headings(in: lines, valid: ["1", "2", "3", "10"])
        #expect(found == [.init(number: "2", letter: "c"), .init(number: "3", letter: nil), .init(number: "1", letter: "b")])
        #expect(ExamGrading.number(of: task("Uppgift 02.", page: 1)) == "2")
    }

    @Test func collidingNumbersStopWholeExamGrading() {
        #expect(!ExamGrading.hasClearNumbers([task("A1", page: 1), task("B1", page: 2)]))
        #expect(ExamGrading.hasClearNumbers([task("1", page: 1), task("2", page: 2)]))
    }

    @Test func aTaskRunsUntilTheNextOneStarts() {
        let tasks = [task("1", page: 2), task("2", page: 4), task("3", page: 4)]
        #expect(ExamGrading.pages(for: tasks[0], among: tasks, pageCount: 9) == [2, 3, 4])
        #expect(ExamGrading.pages(for: tasks[2], among: tasks, pageCount: 9) == [4, 5, 6, 7])
    }

    @Test func pointsForAPartAreOnlyTakenWhenWritten() {
        let text = "Uppgift 2 [3 p]\na) Bestäm M. (1 p)\nb) Bestäm W.\nc) Bestäm σ. [1,5 p]"
        #expect(ExamGrading.points(forPart: "a", in: text) == 1)
        #expect(ExamGrading.points(forPart: "b", in: text) == nil)
        #expect(ExamGrading.points(forPart: "c", in: text) == 1.5)
        #expect(ExamGrading.points(forPart: "d", in: text) == nil)
    }

    @Test func gradeLimitsAreReadFromTheExam() throws {
        let limits = try #require(ExamGrading.gradeLimits(in: "Betyg Underkänt 3 4 5 Max\nPoäng <14 14 18 21,5 24"))
        #expect(limits == [14, 18, 21.5])
        #expect(ExamGrading.grade(for: 13.5, limits: limits) == "U")
        #expect(ExamGrading.grade(for: 21.5, limits: limits) == "5")
        #expect(ExamGrading.gradeLimits(in: "Ingen tabell") == nil)
        #expect(ExamGrading.limits(from: "18 14 21") == nil)
    }

    @Test func aMissingGradingNeverCountsAsZero() {
        var attempt = ExamAttempt()
        attempt.results["1"] = .init()
        #expect(attempt.total(tasks: ["1"]) == 0)
        #expect(attempt.total(tasks: ["1", "2"]) == nil)
    }

    @Test func theCurrentSavedFormatStillOpens() throws {
        let saved = #"{"gradings":[{"task":"t","reading":"","steps":[],"summary":"s","topic":"","usedAnswerKey":false,"date":0}],"cards":[]}"#
        let study = try JSONDecoder().decode(CourseStudy.self, from: Data(saved.utf8))
        #expect(study.gradings.count == 1)
        #expect(study.attempts.isEmpty)
    }
}

@MainActor @Suite struct WholeExamTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    @Test func unsolvedIsZeroFailedIsNotAndGradedTasksAreNotSentAgain() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let pdf = folder.appending(path: "Tenta.pdf")
        var box = CGRect(x: 0, y: 0, width: 600, height: 400)
        let drawing = try #require(CGContext(pdf as CFURL, mediaBox: &box, nil))
        drawing.beginPDFPage(nil)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: drawing, flipped: false)
        for (index, line) in ["Uppgift 1 (2p)", "Uppgift 2 (2p)", "Uppgift 3 (2p)"].enumerated() {
            (line as NSString).draw(at: CGPoint(x: 40, y: 300 - index * 40), withAttributes: [.font: NSFont.systemFont(ofSize: 18)])
        }
        NSGraphicsContext.current = nil
        drawing.endPDFPage()
        drawing.closePDF()

        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        try await store.add(pdfAt: pdf, courseKey: "a")
        let id = try #require(store.documents.first?.id)
        let tasks = (1...3).map { ExamTask(number: "\($0)", title: "", topic: "T", points: 2, page: 1, quote: "Uppgift \($0) (2p)") }
        store.save(ExamExtraction(maxPoints: 6, tasks: tasks, rejected: 0), wasCut: false, of: id)
        let exam = try #require(store.exam(id, in: "a"))
        let pages = [SolutionPage(name: "1", image: Data([1]), tasks: ["1"]), SolutionPage(name: "2", image: Data([2]), tasks: ["2"])]
        let graded = "=== steg\nstatus: rätt\nBra.\n=== sammanfattning\npoäng: 2\nBra."

        store.ask = { blocks, _, _ in
            if case .text(let prompt) = blocks[0], prompt.contains("grade only task 2") { throw ClaudeCLI.Failure.noAnswer }
            return graded
        }
        await store.gradeWholeExam(courseKey: "a", examID: id, pages: pages, answerKey: nil, model: .sonnet)
        let first = try #require(store.study("a").attempts[id.uuidString])
        #expect(first.results["1"]?.grading?.points == 2)
        #expect(first.results["2"] == nil)
        #expect(first.results["3"] != nil && first.results["3"]?.grading == nil)
        #expect(first.total(tasks: ["1", "2", "3"]) == nil)
        #expect(store.tasksToSend(courseKey: "a", exam: exam, pages: pages, answerKey: nil) == ["2"])

        store.ask = { _, _, _ in graded }
        await store.gradeWholeExam(courseKey: "a", examID: id, pages: pages, answerKey: nil, model: .sonnet)
        #expect(store.study("a").attempts[id.uuidString]?.total(tasks: ["1", "2", "3"]) == 4)

        // Adding only one page later must not turn an earlier grading into zero, and a failure keeps it.
        await store.gradeWholeExam(courseKey: "a", examID: id, pages: [pages[1]], answerKey: nil, model: .sonnet)
        #expect(store.study("a").attempts[id.uuidString]?.results["1"]?.grading?.points == 2)
        #expect(store.unsolvedTasks(courseKey: "a", exam: exam, pages: [pages[1]]) == ["3"])
        store.ask = { _, _, _ in throw ClaudeCLI.Failure.noAnswer }
        await store.gradeWholeExam(courseKey: "a", examID: id, pages: pages, answerKey: nil, model: .sonnet, only: "1")
        #expect(store.study("a").attempts[id.uuidString]?.results["1"]?.grading?.points == 2)
        // A new answer key means the tasks are worth sending again.
        #expect(store.tasksToSend(courseKey: "a", exam: exam, pages: pages, answerKey: id) == ["1", "2"])

        let long = folder.appending(path: "Lang.pdf")
        let pages8 = try #require(CGContext(long as CFURL, mediaBox: &box, nil))
        for _ in 1...8 {
            pages8.beginPDFPage(nil)
            pages8.endPDFPage()
        }
        pages8.closePDF()
        let broken = folder.appending(path: "trasig.jpg")
        try Data("x".utf8).write(to: broken)
        let added = await store.solutionPages([long, broken], exam: exam)
        #expect(added.pages.count == 8)
        #expect(added.unread == ["trasig.jpg"])
        store.delete(id)
        #expect(store.study("a").attempts.isEmpty)
    }
}
