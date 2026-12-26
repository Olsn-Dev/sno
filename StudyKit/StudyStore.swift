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
    // Optional so that databases from before these existed still open.
    var kind: String?
    var analysedAt: Date?
    var statedMaxPoints: Double?
    var rejectedTasks: Int?
    var analysisWasCut: Bool?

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

@Model
final class ExamTaskRecord {
    var documentID: UUID
    var order: Int
    var number: String
    var title: String
    var topic: String
    var points: Double?
    var page: Int
    var quote: String

    init(documentID: UUID, order: Int, task: ExamTask) {
        self.documentID = documentID
        self.order = order
        number = task.number
        title = task.title
        topic = task.topic
        points = task.points
        page = task.page
        quote = task.quote
    }
}

struct StudyDocument: Identifiable, Equatable, Sendable {
    let id: UUID
    let courseKey: String
    let title: String
    let pageCount: Int
    let pagesWithoutText: Int
    let kind: MaterialKind
    let isAnalysed: Bool

    var hasText: Bool { pagesWithoutText < pageCount }
}

enum ImportError: Error, Equatable {
    case unreadable, locked, alreadyAdded, notSaved
}

@MainActor @Observable
final class StudyStore {
    private(set) var documents: [StudyDocument] = []
    /// One conversation per course.
    var chats: [String: [ChatTurn]] = [:]
    var analysis: [String: AnalysisState] = [:]
    var busy: Set<String> = []
    var drafts: [String: Draft] = [:]
    /// Apple's model on the Mac. Off unless the app turns it on, so that tests never depend on it.
    @ObservationIgnored var local = LocalModel.none
    var stopRequested: Set<String> = []
    /// Courses whose saved progress could not be read. It is left untouched.
    @ObservationIgnored private var unreadable: Set<String> = []
    var problems: [String: String] = [:]
    @ObservationIgnored var ask: Ask = { blocks, system, model in
        try await ClaudeCLI.locate().converse(blocks, system: system, model: model)
    }
    private var studies: [String: CourseStudy] = [:]
    private let container: ModelContainer
    private let files: URL
    private var context: ModelContext { container.mainContext }

    init(folder: URL) throws {
        files = folder.appending(path: "Files", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        container = try ModelContainer(
            for: StudyDocumentRecord.self, StudyPageRecord.self, ExamTaskRecord.self,
                CourseStudyRecord.self,
            configurations: ModelConfiguration(url: folder.appending(path: "Study.store")))
        reload()
        for record in (try? context.fetch(FetchDescriptor<CourseStudyRecord>())) ?? [] {
            if let study = try? JSONDecoder().decode(CourseStudy.self, from: record.data) {
                studies[record.courseKey] = study
            } else {
                unreadable.insert(record.courseKey)
            }
        }
    }

    func study(_ courseKey: String) -> CourseStudy { studies[courseKey] ?? CourseStudy() }

    func update(_ courseKey: String, _ change: (inout CourseStudy) -> Void) {
        guard !unreadable.contains(courseKey) else { return }
        var value = study(courseKey)
        change(&value)
        studies[courseKey] = value
        guard let data = try? JSONEncoder().encode(value) else { return }
        let descriptor = FetchDescriptor<CourseStudyRecord>(predicate: #Predicate { $0.courseKey == courseKey })
        if let record = try? context.fetch(descriptor).first {
            record.data = data
        } else {
            context.insert(CourseStudyRecord(courseKey: courseKey, data: data))
        }
        try? context.save()
    }

    /// Nil when the study database cannot be opened. The rest of the app works without it.
    static func live() -> StudyStore? {
        var folder = URL.applicationSupportDirectory.appending(path: "Sno/Study", directoryHint: .isDirectory)
        #if DEBUG
        // Tests run inside the app and must never touch the student's own material. The argument is for trying things.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            folder = URL.temporaryDirectory.appending(path: "SnoTestStudy-\(UUID().uuidString)", directoryHint: .isDirectory)
        } else if let path = UserDefaults.standard.string(forKey: "studyFolder") {
            folder = URL(fileURLWithPath: path, isDirectory: true)
        }
        #endif
        let store = try? StudyStore(folder: folder)
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return store }
        #endif
        store?.local = .apple
        return store
    }

    func documents(for courseKey: String) -> [StudyDocument] {
        documents.filter { $0.courseKey == courseKey }
    }

    /// Copies the PDF into Snø's folder and stores its text page by page. Nothing leaves the Mac.
    func add(pdfAt url: URL, courseKey: String, kind: MaterialKind? = nil) async throws {
        let (data, pages) = try await Task.detached { try Self.read(url) }.value
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let duplicate = FetchDescriptor<StudyDocumentRecord>(
            predicate: #Predicate { $0.courseKey == courseKey && $0.digest == digest })
        guard try context.fetchCount(duplicate) == 0 else { throw ImportError.alreadyAdded }

        let id = UUID()
        try data.write(to: file(for: id), options: .atomic)
        let record = StudyDocumentRecord(
            id: id, courseKey: courseKey, title: url.deletingPathExtension().lastPathComponent,
            digest: digest, pageCount: pages.count,
            pagesWithoutText: pages.count { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        var kind = kind
        let title = url.deletingPathExtension().lastPathComponent
        // Only when the file name says nothing. An answer key must never be counted as an exam.
        if kind == nil, MaterialKind.guess(from: title) == .other, !MaterialKind.namesAnswerKey(title),
           let first = pages.first, !first.isEmpty {
            // Exams are recognised by a fixed rule, since the model also calls books and answer keys exams.
            if MaterialKind.readsLikeExam(first) {
                kind = .exam
            } else if await local.looksLikeNotes(first) {
                kind = .notes
            }
        }
        record.kind = kind?.rawValue
        context.insert(record)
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

    func setKind(_ kind: MaterialKind, of id: UUID) {
        record(id)?.kind = kind.rawValue
        try? context.save()
        reload()
    }

    func save(_ extraction: ExamExtraction, wasCut: Bool, of id: UUID) {
        // The file may have been removed while Claude was reading it.
        guard let record = record(id) else { return }
        try? context.delete(model: ExamTaskRecord.self, where: #Predicate { $0.documentID == id })
        for (order, task) in extraction.tasks.enumerated() {
            context.insert(ExamTaskRecord(documentID: id, order: order, task: task))
        }
        record.analysedAt = .now
        record.statedMaxPoints = extraction.maxPoints
        record.rejectedTasks = extraction.rejected
        record.analysisWasCut = wasCut
        try? context.save()
        reload()
    }

    /// Only files that are still marked as exams count.
    func analysedExams(for courseKey: String) -> [AnalysedExam] {
        documents(for: courseKey).filter { $0.kind == .exam && $0.isAnalysed }.compactMap { document in
            guard let record = record(document.id) else { return nil }
            let id = document.id
            let descriptor = FetchDescriptor<ExamTaskRecord>(
                predicate: #Predicate { $0.documentID == id }, sortBy: [SortDescriptor(\.order)])
            let tasks = ((try? context.fetch(descriptor)) ?? []).map {
                ExamTask(number: $0.number, title: $0.title, topic: $0.topic, points: $0.points,
                         page: $0.page, quote: $0.quote)
            }
            return AnalysedExam(id: id, title: document.title, maxPoints: record.statedMaxPoints,
                                rejected: record.rejectedTasks ?? 0, wasCut: record.analysisWasCut ?? false, tasks: tasks)
        }
    }

    private func record(_ id: UUID) -> StudyDocumentRecord? {
        try? context.fetch(FetchDescriptor<StudyDocumentRecord>(predicate: #Predicate { $0.id == id })).first
    }

    func delete(_ id: UUID) {
        if let courseKey = documents.first(where: { $0.id == id })?.courseKey, studies[courseKey] != nil {
            update(courseKey) {
                $0.cards.removeAll { $0.documentID == id }
                $0.attempts[id.uuidString] = nil
                $0.links.removeAll { $0.documentID == id }
            }
        }
        try? context.delete(model: ExamTaskRecord.self, where: #Predicate { $0.documentID == id })
        try? context.delete(model: StudyPageRecord.self, where: #Predicate { $0.documentID == id })
        try? context.delete(model: StudyDocumentRecord.self, where: #Predicate { $0.id == id })
        try? context.save()
        try? FileManager.default.removeItem(at: file(for: id))
        reload()
    }

    func deleteAll(courseKey: String) {
        documents(for: courseKey).forEach { delete($0.id) }
        chats[courseKey] = nil
        analysis[courseKey] = nil
        studies[courseKey] = nil
        try? context.delete(model: CourseStudyRecord.self, where: #Predicate { $0.courseKey == courseKey })
        try? context.save()
    }

    func file(for id: UUID) -> URL {
        files.appending(path: "\(id.uuidString).pdf")
    }

    private func reload() {
        let descriptor = FetchDescriptor<StudyDocumentRecord>(sortBy: [SortDescriptor(\.addedAt)])
        documents = ((try? context.fetch(descriptor)) ?? []).map {
            StudyDocument(id: $0.id, courseKey: $0.courseKey, title: $0.title,
                          pageCount: $0.pageCount, pagesWithoutText: $0.pagesWithoutText,
                          kind: $0.kind.flatMap(MaterialKind.init) ?? .guess(from: $0.title),
                          isAnalysed: $0.analysedAt != nil)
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
