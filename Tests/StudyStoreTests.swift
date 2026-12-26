import AppKit
import Testing
@testable import Sno

@MainActor @Suite struct StudyStoreTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    /// Draws a PDF with one page per string. An empty string gives a page without text.
    private func makePDF(_ name: String, pages: [String]) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(name).pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 400)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        for text in pages {
            context.beginPDFPage(nil)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            (text as NSString).draw(at: CGPoint(x: 40, y: 200), withAttributes: [.font: NSFont.systemFont(ofSize: 18)])
            NSGraphicsContext.current = nil
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    @Test func storesTheTextPageByPageAndSurvivesAReload() async throws {
        let pdf = try makePDF("Lecture 5", pages: ["Shear stress", "", "Torsion"])
        let data = folder.appending(path: "data", directoryHint: .isDirectory)
        try await StudyStore(folder: data).add(pdfAt: pdf, courseKey: "a")

        let store = try StudyStore(folder: data)
        let document = try #require(store.documents(for: "a").first)
        #expect(document.title == "Lecture 5")
        #expect(document.pageCount == 3)
        #expect(document.pagesWithoutText == 1)
        let pages = store.pages(of: document.id)
        #expect(pages.count == 3)
        #expect(pages.first?.contains("Shear stress") == true)
        #expect(pages.last?.contains("Torsion") == true)
        #expect(FileManager.default.fileExists(atPath: store.file(for: document.id).path))
    }

    @Test func theSameFileIsOnlyAddedOncePerCourse() async throws {
        let pdf = try makePDF("Exam", pages: ["Question 1"])
        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        try await store.add(pdfAt: pdf, courseKey: "a")
        await #expect(throws: ImportError.alreadyAdded) { try await store.add(pdfAt: pdf, courseKey: "a") }
        try await store.add(pdfAt: pdf, courseKey: "b")
        #expect(store.documents.count == 2)
    }

    @Test func deletingACourseRemovesItsFilesAndPagesOnly() async throws {
        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        try await store.add(pdfAt: makePDF("One", pages: ["x"]), courseKey: "a")
        try await store.add(pdfAt: makePDF("Two", pages: ["y"]), courseKey: "b")
        let removed = try #require(store.documents(for: "a").first)

        store.deleteAll(courseKey: "a")
        #expect(store.documents.map(\.courseKey) == ["b"])
        #expect(store.pages(of: removed.id).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.file(for: removed.id).path))
    }

    @Test func aFileThatIsNotAPDFIsRejected() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "notes.pdf")
        try Data("not a pdf".utf8).write(to: url)
        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        await #expect(throws: ImportError.unreadable) { try await store.add(pdfAt: url, courseKey: "a") }
        #expect(store.documents.isEmpty)
    }
}
