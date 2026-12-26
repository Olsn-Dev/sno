import AppKit
import Testing
@testable import Sno

@Suite struct ExamAnalysisTests {
    private let pages = ["Uppgift 1 – Solid (7p)", "Uppgift 2 – Master Model (1,5p)"]

    @Test func theKindIsGuessedFromTheName() {
        #expect(MaterialKind.guess(from: "TentaPoDI2021-01-14") == .exam)
        #expect(MaterialKind.guess(from: "Dugga_2025") == .exam)
        #expect(MaterialKind.guess(from: "Facit tenta 2024") == .other)
        #expect(MaterialKind.guess(from: "Föreläsning 3".decomposedStringWithCanonicalMapping) == .notes)
        #expect(MaterialKind.guess(from: "Formelblad") == .other)
    }

    @Test func pointsMustBeWrittenInTheQuote() {
        #expect(ExamAnalysis.states(1.5, in: "Skapa block (1,5p)"))
        #expect(ExamAnalysis.states(2, in: "Uppgift 2 [2 p]"))
        #expect(ExamAnalysis.states(4, in: "Värd 4 poäng"))
        #expect(!ExamAnalysis.states(5, in: "Skapa block (1,5p)"))
        #expect(!ExamAnalysis.states(2, in: "Uppgift 2 på sidan"))
    }

    @Test func tasksWithAQuoteThatIsNotOnThePageAreDropped() throws {
        let reply = """
        {"maxPoints": 9, "tasks": [
          {"topic": "Solid", "points": 7, "page": 1, "quote": "Uppgift 1 – Solid (7p)"},
          {"topic": "Master Model", "points": 3, "page": 2, "quote": "Master Model (1,5p)"},
          {"topic": "Påhitt", "points": 2, "page": 2, "quote": "Uppgift 3 – Ytor (2p)"}]}
        """
        let result = try #require(ExamAnalysis.extraction(from: reply, pages: pages))
        #expect(result.tasks.map(\.topic) == ["Solid", "Master Model"])
        // Three points is not what the quote says.
        #expect(result.tasks.map(\.points) == [7, nil])
        #expect(result.rejected == 1)
        let exam = AnalysedExam(id: UUID(), title: "T", maxPoints: result.maxPoints, rejected: 0,
                                wasCut: false, tasks: result.tasks)
        #expect(exam.sumIsOff)
    }

    @Test func anUnreadableReplyIsNotAResult() {
        #expect(ExamAnalysis.extraction(from: "Tyvärr", pages: pages) == nil)
        #expect(ExamAnalysis.extraction(from: #"{"tasks": []}"#, pages: pages) == nil)
    }

    @Test func frequencyCountsExamsNotTasks() throws {
        func task(_ topic: String, _ points: Double) -> ExamTask {
            ExamTask(number: "", title: "", topic: topic, points: points, page: 1, quote: "q")
        }
        func exam(_ tasks: [ExamTask]) -> AnalysedExam {
            AnalysedExam(id: UUID(), title: "T", maxPoints: nil, rejected: 0, wasCut: false, tasks: tasks)
        }
        let topics = ExamAnalysis.topics(in: [exam([task("Skal", 1), task("skal", 2), task("Ytor", 8)]),
                                              exam([task("Skal", 1)])])
        #expect(topics.map(\.name) == ["Skal", "Ytor"])
        #expect(topics.map(\.examCount) == [2, 1])
        #expect(topics.first?.averagePoints == 2)
    }

    @MainActor @Test func eachExamIsSentOnceAndForgottenWithItsFile() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let pdf = folder.appending(path: "Tenta.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 400)
        let drawing = try #require(CGContext(pdf as CFURL, mediaBox: &box, nil))
        drawing.beginPDFPage(nil)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: drawing, flipped: false)
        ("Uppgift 1 (7p)" as NSString).draw(at: CGPoint(x: 40, y: 200), withAttributes: [.font: NSFont.systemFont(ofSize: 18)])
        NSGraphicsContext.current = nil
        drawing.endPDFPage()
        drawing.closePDF()

        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        try await store.add(pdfAt: pdf, courseKey: "a")
        var sent = 0
        let ask: (String) async throws -> String = { _ in
            sent += 1
            return #"{"maxPoints": 7, "tasks": [{"topic": "Solid", "points": 7, "page": 1, "quote": "Uppgift 1 (7p)"}]}"#
        }
        await store.analyse(courseKey: "a", model: .sonnet, ask: ask)
        await store.analyse(courseKey: "a", model: .sonnet, ask: ask)
        #expect(sent == 1)
        let exam = try #require(store.analysedExams(for: "a").first)
        #expect(exam.foundPoints == 7)

        store.setKind(.other, of: exam.id)
        #expect(store.analysedExams(for: "a").isEmpty)
        store.setKind(.exam, of: exam.id)
        store.delete(exam.id)
        #expect(store.analysedExams(for: "a").isEmpty)
    }
}
