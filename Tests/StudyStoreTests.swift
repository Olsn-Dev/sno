import AppKit
import PDFKit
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

    @Test func picturePagesAreReadWithoutTouchingRealText() async throws {
        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        store.readImage = { _, page in page == 3 ? "" : "read from picture \(page)" }
        try await store.add(pdfAt: makePDF("Mixed", pages: ["", "Torsion", ""]), courseKey: "a")
        await store.imageReading?.value

        let document = try #require(store.documents(for: "a").first)
        let pages = store.pages(of: document.id)
        #expect(pages[0] == "read from picture 1")
        #expect(pages[1].contains("Torsion"))
        #expect(pages[2].isEmpty)
        #expect(document.pagesWithoutText == 1)
        // A page with nothing on it is not tried again.
        #expect(!document.awaitsImageText)
    }

    @Test func aScannedFirstPageStillTellsTheKindOfFile() async throws {
        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        store.readImage = { _, _ in "Tentamen i hållfasthetslära" }
        try await store.add(pdfAt: makePDF("scan 0042", pages: [""]), courseKey: "a")
        #expect(store.documents.first?.kind == .exam)
        await store.imageReading?.value
    }

    @Test func filesAddedBeforeAreReadAtTheNextStart() async throws {
        let data = folder.appending(path: "data", directoryHint: .isDirectory)
        try await StudyStore(folder: data).add(pdfAt: makePDF("Old", pages: [""]), courseKey: "a")

        let store = try StudyStore(folder: data)
        store.readImage = { _, _ in "now readable" }
        store.readUnreadImages()
        await store.imageReading?.value

        let document = try #require(store.documents(for: "a").first)
        #expect(store.pages(of: document.id) == ["now readable"])
        #expect(document.hasText)
    }

    @Test func aFileRemovedWhileBeingReadStaysRemoved() async throws {
        let data = folder.appending(path: "data", directoryHint: .isDirectory)
        try await StudyStore(folder: data).add(pdfAt: makePDF("Gone", pages: [""]), courseKey: "a")
        let store = try StudyStore(folder: data)
        let id = try #require(store.documents.first?.id)
        store.readImage = { _, _ in
            await store.delete(id)
            return "too late"
        }
        store.readUnreadImages()
        await store.imageReading?.value

        #expect(store.documents.isEmpty)
        #expect(store.pages(of: id).isEmpty)
    }

    @Test func appleTextRecognitionReadsAPictureOfText() async throws {
        // The text is drawn into a bitmap first, so the PDF has no text layer.
        let picture = NSImage(size: NSSize(width: 400, height: 400), flipped: false) { box in
            NSColor.white.setFill()
            box.fill()
            ("Shear stress and torsion" as NSString).draw(
                at: CGPoint(x: 30, y: 200),
                withAttributes: [.font: NSFont.systemFont(ofSize: 24), .foregroundColor: NSColor.black])
            return true
        }
        let bitmap = try #require(picture.cgImage(forProposedRect: nil, context: nil, hints: nil))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "scan.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 400)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.draw(bitmap, in: box)
        context.endPDFPage()
        context.closePDF()

        #expect(PDFDocument(url: url)?.page(at: 0)?.string?.isEmpty != false)
        let text = await TextReader.text(of: url, page: 1)
        #expect(text.lowercased().contains("torsion"))
    }
}
