import CryptoKit
import Foundation
import PDFKit
import SwiftData

@Model
final class StudyDocumentRecord {
    @Attribute(.unique) var id: UUID
    /// The stable key of the course in the main app. Study data lives in its own database.
    var courseKey: String
    var title: String
    var digest: String
    var pageCount: Int
    var pagesWithoutText: Int
    var addedAt: Date

    init(id: UUID, courseKey: String, title: String, digest: String, pageCount: Int, pagesWithoutText: Int) {
        self.id = id
        self.courseKey = courseKey
        self.title = title
        self.digest = digest
        self.pageCount = pageCount
        self.pagesWithoutText = pagesWithoutText
        addedAt = .now
    }
}

@Model
final class StudyPageRecord {
    var documentID: UUID
    /// Counted from 1, as in a PDF viewer.
    var number: Int
    var text: String

    init(documentID: UUID, number: Int, text: String) {
        self.documentID = documentID
        self.number = number
        self.text = text
    }
}

struct StudyDocument: Identifiable, Equatable, Sendable {
    let id: UUID
    let courseKey: String
    let title: String
    let pageCount: Int
    let pagesWithoutText: Int
}

enum ImportError: Error, Equatable {
    case unreadable, locked, alreadyAdded, notSaved
}

@MainActor @Observable
final class StudyStore {
    private(set) var documents: [StudyDocument] = []
    /// One conversation per course.
    var chats: [String: [ChatTurn]] = [:]
    private let container: ModelContainer
    private let files: URL
    private var context: ModelContext { container.mainContext }

    init(folder: URL) throws {
        files = folder.appending(path: "Files", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        container = try ModelContainer(
            for: StudyDocumentRecord.self, StudyPageRecord.self,
            configurations: ModelConfiguration(url: folder.appending(path: "Study.store")))
        reload()
    }

    /// Nil when the study database cannot be opened. The rest of the app works without it.
    static func live() -> StudyStore? {
        try? StudyStore(folder: URL.applicationSupportDirectory.appending(path: "Sno/Study", directoryHint: .isDirectory))
    }

    func documents(for courseKey: String) -> [StudyDocument] {
        documents.filter { $0.courseKey == courseKey }
    }

    /// Copies the PDF into Snø's folder and stores its text page by page. Nothing leaves the Mac.
    func add(pdfAt url: URL, courseKey: String) async throws {
        let (data, pages) = try await Task.detached { try Self.read(url) }.value
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let duplicate = FetchDescriptor<StudyDocumentRecord>(
            predicate: #Predicate { $0.courseKey == courseKey && $0.digest == digest })
        guard try context.fetchCount(duplicate) == 0 else { throw ImportError.alreadyAdded }

        let id = UUID()
        try data.write(to: file(for: id), options: .atomic)
        context.insert(StudyDocumentRecord(
            id: id, courseKey: courseKey, title: url.deletingPathExtension().lastPathComponent,
            digest: digest, pageCount: pages.count,
            pagesWithoutText: pages.count { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }))
        for (index, text) in pages.enumerated() {
            context.insert(StudyPageRecord(documentID: id, number: index + 1, text: text))
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            try? FileManager.default.removeItem(at: file(for: id))
            throw ImportError.notSaved
        }
        reload()
    }

    func pages(of id: UUID) -> [String] {
        let descriptor = FetchDescriptor<StudyPageRecord>(
            predicate: #Predicate { $0.documentID == id }, sortBy: [SortDescriptor(\.number)])
        return (try? context.fetch(descriptor))?.map(\.text) ?? []
    }

    func delete(_ id: UUID) {
        try? context.delete(model: StudyPageRecord.self, where: #Predicate { $0.documentID == id })
        try? context.delete(model: StudyDocumentRecord.self, where: #Predicate { $0.id == id })
        try? context.save()
        try? FileManager.default.removeItem(at: file(for: id))
        reload()
    }

    func deleteAll(courseKey: String) {
        documents(for: courseKey).forEach { delete($0.id) }
        chats[courseKey] = nil
    }

    func file(for id: UUID) -> URL {
        files.appending(path: "\(id.uuidString).pdf")
    }

    private func reload() {
        let descriptor = FetchDescriptor<StudyDocumentRecord>(sortBy: [SortDescriptor(\.addedAt)])
        documents = ((try? context.fetch(descriptor)) ?? []).map {
            StudyDocument(id: $0.id, courseKey: $0.courseKey, title: $0.title,
                          pageCount: $0.pageCount, pagesWithoutText: $0.pagesWithoutText)
        }
    }

    private nonisolated static func read(_ url: URL) throws -> (Data, [String]) {
        guard let data = try? Data(contentsOf: url), let pdf = PDFDocument(data: data) else {
            throw ImportError.unreadable
        }
        guard !pdf.isLocked else { throw ImportError.locked }
        guard pdf.pageCount > 0 else { throw ImportError.unreadable }
        return (data, (0..<pdf.pageCount).map { pdf.page(at: $0)?.string ?? "" })
    }
}
