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
    /// When the pages without a text layer were read from their pictures. Set even if nothing was found.
    var imagesReadAt: Date?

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
    /// Some pages are still to be read from their pictures.
    var awaitsImageText = false

    var hasText: Bool { pagesWithoutText < pageCount }
}

enum ImportError: Error, Equatable {
    case unreadable, locked, alreadyAdded, notSaved
}

@MainActor @Observable
final class StudyStore {
    private(set) var documents: [StudyDocument] = []
    /// One conversation per course.
    var chats: [String: [ChatTurn]] = [:] {
        didSet {
            for key in Set(chats.keys).union(oldValue.keys) where chats[key] != oldValue[key] { saveChat(key) }
        }
    }
    @ObservationIgnored var unreadableChats: Set<String> = []
    @ObservationIgnored var chatTasks: [String: Task<Void, Never>] = [:]
    var analysis: [String: AnalysisState] = [:]
    var busy: Set<String> = []
    var usage: ClaudeUsage?
    var usageProvider: AIProvider?
    @ObservationIgnored var usageRead: Date?
    var drafts: [String: Draft] = [:]
    /// What is being written in each chat, kept while the student looks at something else.
    var chatDrafts: [String: ChatDraft] = [:]
    /// Apple's model on the Mac. Off unless the app turns it on, so that tests never depend on it.
    @ObservationIgnored var local = LocalModel.none
    /// Reads the text in the picture of a page. Off unless the app turns it on, like the local model.
    @ObservationIgnored var readImage: (@Sendable (_ file: URL, _ page: Int) async -> String)?
    /// Reads one file at a time, so that a long scan never competes with another.
    @ObservationIgnored private(set) var imageReading: Task<Void, Never>?
    var stopRequested: Set<String> = []
    /// The courses where guided learning is on.
    var guides: [String: GuideState] = [:] {
        didSet {
            for key in Set(guides.keys).union(oldValue.keys) where guides[key] != oldValue[key] { saveChat(key) }
        }
    }
    /// What has been said to Snø about the plans since the app was opened, and what to take back.
    var planTalk: [PlanTalk.Message] = []
    var planTalkBefore: [PlanTalk.Before] = [] { didSet { saveUndo() } }
    /// Levels that have been given new days, and what to take back.
    var placements: [Placement] = [] { didSet { saveUndo() } }
    var placementsBefore: [PlacementUndo] = [] { didSet { saveUndo() } }
    /// The courses that have an exam ahead, which share the day's levels between them.
    var activeCourses: [String] = [] {
        didSet { planCache = [:] }
    }
    /// Set when a break was noticed, to say that the plan starts again calmly.
    var welcomeBack = false
    /// Set when something could not be written to disk.
    var saveFailed = false
    /// The level test under way in a course.
    var tests: [String: LevelTest] = [:]
    /// The evaluation under way in a course.
    var diagnostics: [String: Diagnostic] = [:]
    @ObservationIgnored var searchWeb: @Sendable (String, String, ClaudeModel) async throws -> WebAnswer = { prompt, system, model in
        try await AI.searchWeb(prompt, system: system, model: model)
    }
    /// Whether Snø draws when it explains, without being asked.
    @ObservationIgnored var chatMemory: @MainActor () -> ChatMemory = { .current }
    /// What Snø knows about the student, see `StudentMemory`. Changed with `changeStudent`.
    private(set) var student = StudentMemory()
    @ObservationIgnored var knowsStudent: @MainActor () -> Bool = { StudentMemory.isOn }
    @ObservationIgnored private var studentUnreadable = false
    @ObservationIgnored var drawsFigures: @MainActor () -> Bool = { UserDefaults.standard.bool(forKey: Figure.key) }
    @ObservationIgnored var webSearchAllowed: @MainActor () -> Bool = {
        UserDefaults.standard.object(forKey: "webSearch") as? Bool ?? true
    }
    /// Courses whose saved progress could not be read. It is left untouched.
    @ObservationIgnored private var unreadable: Set<String> = []
    var problems: [String: String] = [:]
    @ObservationIgnored var ask: Ask = { blocks, system, model in
        try await AI.converse(blocks, system: system, model: model)
    }
    private(set) var studies: [String: CourseStudy] = [:] {
        didSet { planCache = [:] }
    }
    /// The plans already worked out. A page asks for the same ones many times while it is drawn.
    @ObservationIgnored var planCache: [PlanKey: [PlanDay]] = [:]
    /// The analysed exams of each course, read once. The plans ask for them over and over, also while drawing.
    @ObservationIgnored private var examCache: [String: [AnalysedExam]] = [:]
    private let container: ModelContainer
    private let files: URL
    private let undoFile: URL
    private let studentFile: URL
    var context: ModelContext { container.mainContext }

    init(folder: URL) throws {
        files = folder.appending(path: "Files", directoryHint: .isDirectory)
        undoFile = folder.appending(path: "undo.json")
        studentFile = folder.appending(path: "student.json")
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        container = try ModelContainer(
            for: StudyDocumentRecord.self, StudyPageRecord.self, ExamTaskRecord.self,
                CourseStudyRecord.self, ChatRecord.self,
            configurations: ModelConfiguration(url: folder.appending(path: "Study.store")))
        reload()
        loadChats()
        loadUndo()
        loadStudent()
        for record in (try? context.fetch(FetchDescriptor<CourseStudyRecord>())) ?? [] {
            if let study = try? JSONDecoder().decode(CourseStudy.self, from: record.data) {
                studies[record.courseKey] = study
            } else {
                unreadable.insert(record.courseKey)
            }
        }
    }

    /// What can still be taken back. It outlives the app, but not the day: by then the plan has moved on,
    /// and going back would undo more than the one change.
    private struct Undo: Codable {
        var saved: Date
        var talk: [PlanTalk.Before]
        var placements: [Placement]
        var placed: [PlacementUndo]
    }

    private func saveUndo() {
        let undo = Undo(saved: .now, talk: planTalkBefore, placements: placements, placed: placementsBefore)
        try? JSONEncoder().encode(undo).write(to: undoFile, options: .atomic)
    }

    private func loadUndo() {
        guard let data = try? Data(contentsOf: undoFile), let undo = try? JSONDecoder().decode(Undo.self, from: data),
              Swedish.calendar.isDateInToday(undo.saved) else { return }
        // All read before the first is set, since each one saves them all.
        (planTalkBefore, placements, placementsBefore) = (undo.talk, undo.placements, undo.placed)
    }

    private func loadStudent() {
        guard let data = try? Data(contentsOf: studentFile) else { return }
        if let saved = try? JSONDecoder().decode(StudentMemory.self, from: data) {
            student = saved
            student.prune()
        } else {
            // Left as it is, and never written over.
            studentUnreadable = true
        }
    }

    @discardableResult
    func changeStudent<Result>(_ change: (inout StudentMemory) -> Result) -> Result {
        var changed = student
        let result = change(&changed)
        guard changed != student else { return result }
        student = changed
        guard !studentUnreadable else { return result }
        do {
            try JSONEncoder().encode(changed).write(to: studentFile, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
        return result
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
        do {
            try context.save()
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    /// Nil when the study database cannot be opened. The rest of the app works without it.
    static func live() -> StudyStore? {
        var folder = AppIdentity.folder.appending(path: "Study", directoryHint: .isDirectory)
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
        store?.readImage = { file, page in await TextReader.text(of: file, page: page) }
        store?.readUnreadImages()
        return store
    }

    func documents(for courseKey: String) -> [StudyDocument] {
        documents.filter { $0.courseKey == courseKey }
    }

    /// Copies the PDF into Snø's folder and stores its text page by page. Nothing leaves the Mac.
    /// Pages without a text layer are read from their pictures afterwards, see `readUnreadImages`.
    func add(pdfAt url: URL, courseKey: String, kind: MaterialKind? = nil) async throws {
        var (data, pages) = try await Task.detached { try Self.read(url) }.value
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let duplicate = FetchDescriptor<StudyDocumentRecord>(
            predicate: #Predicate { $0.courseKey == courseKey && $0.digest == digest })
        guard try context.fetchCount(duplicate) == 0 else { throw ImportError.alreadyAdded }

        let id = UUID()
        try data.write(to: file(for: id), options: .atomic)
        let record = StudyDocumentRecord(
            id: id, courseKey: courseKey, title: url.deletingPathExtension().lastPathComponent,
            digest: digest, pageCount: pages.count,
            pagesWithoutText: pages.count(where: Self.isBlank))
        // The first page tells what kind of file it is, so a scanned one is read before the guess.
        if kind == nil, let readImage, pages.first.map(Self.isBlank) == true {
            pages[0] = await readImage(file(for: id), 1)
            record.pagesWithoutText = pages.count(where: Self.isBlank)
        }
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
        readUnreadImages()
    }

    /// Also picks up files added before this existed, and ones that were interrupted.
    func readUnreadImages() {
        guard readImage != nil else { return }
        reload()
        guard imageReading == nil else { return }
        imageReading = Task {
            var tried: Set<UUID> = []
            while let next = documents.first(where: { $0.awaitsImageText && !tried.contains($0.id) }) {
                tried.insert(next.id)
                await readImagePages(of: next.id)
            }
            imageReading = nil
        }
    }

    /// Only pages without any text are read. Each is saved as it comes, so quitting loses nothing.
    private func readImagePages(of id: UUID) async {
        guard let readImage else { return }
        let descriptor = FetchDescriptor<StudyPageRecord>(
            predicate: #Predicate { $0.documentID == id }, sortBy: [SortDescriptor(\.number)])
        let blank = ((try? context.fetch(descriptor)) ?? []).filter { Self.isBlank($0.text) }.map(\.number)
        for number in blank {
            let text = await readImage(file(for: id), number)
            // The file may have been removed while the page was read.
            guard let record = record(id) else { return }
            guard !Self.isBlank(text),
                  let page = (try? context.fetch(descriptor))?.first(where: { $0.number == number }) else { continue }
            page.text = text
            record.pagesWithoutText = max(0, record.pagesWithoutText - 1)
            try? context.save()
            reload()
        }
        record(id)?.imagesReadAt = .now
        try? context.save()
        reload()
    }

    private nonisolated static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
        // Read before the cache is looked in, so that a view still hears when the documents change.
        let exams = documents(for: courseKey).filter { $0.kind == .exam && $0.isAnalysed }
        if let cached = examCache[courseKey] { return cached }
        let read: [AnalysedExam] = exams.compactMap { document in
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
        examCache[courseKey] = read
        return read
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
        unreadableChats.remove(courseKey)
        try? context.delete(model: ChatRecord.self, where: #Predicate { $0.courseKey == courseKey })
        // The course's chat and those of its levels.
        for key in Set(chats.keys).union(guides.keys) where key == courseKey || key.hasPrefix(courseKey + "\u{1F}") {
            clearChat(key)
        }
        analysis[courseKey] = nil
        changeStudent { $0.forget(course: courseKey) }
        // The days studied stay counted towards the rank when the course goes.
        if courseKey != Self.gameKey {
            let course = study(courseKey)
            let days = (course.goals + course.levelDays + course.passed.values).map { Swedish.calendar.startOfDay(for: $0) }
            if !days.isEmpty {
                update(Self.gameKey) { game in game.goals = Array(Set(game.goals + days)).sorted() }
            }
        }
        studies[courseKey] = nil
        try? context.delete(model: CourseStudyRecord.self, where: #Predicate { $0.courseKey == courseKey })
        try? context.save()
    }

    func file(for id: UUID) -> URL {
        files.appending(path: "\(id.uuidString).pdf")
    }

    /// Nil for any name Snø did not make itself. The names come from the saved chats, and so from a restored backup,
    /// which must not be able to point at other files on the Mac.
    func pictureFile(_ name: String) -> URL? {
        guard name.hasPrefix(ChatPictures.prefix), name.hasSuffix(".jpg"),
              UUID(uuidString: String(name.dropFirst(ChatPictures.prefix.count).dropLast(4))) != nil else { return nil }
        let file = files.appending(path: name)
        // Not a link or a folder either. One that is yet to be written has no type.
        let type = try? FileManager.default.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType
        return type == nil || type == .typeRegular ? file : nil
    }

    /// Chat pictures on the disk that no chat has any more.
    func strayPictures(keeping used: Set<String>) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: files.path)) ?? [])
            .filter { $0.hasPrefix(ChatPictures.prefix) && !used.contains($0) }
    }

    private func reload() {
        // Everything that changes an analysis ends here.
        examCache = [:]
        planCache = [:]
        let descriptor = FetchDescriptor<StudyDocumentRecord>(sortBy: [SortDescriptor(\.addedAt)])
        documents = ((try? context.fetch(descriptor)) ?? []).map {
            StudyDocument(id: $0.id, courseKey: $0.courseKey, title: $0.title,
                          pageCount: $0.pageCount, pagesWithoutText: $0.pagesWithoutText,
                          kind: $0.kind.flatMap(MaterialKind.init) ?? .guess(from: $0.title),
                          isAnalysed: $0.analysedAt != nil,
                          awaitsImageText: readImage != nil && $0.pagesWithoutText > 0 && $0.imagesReadAt == nil)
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
