import Foundation
import SwiftData

@Model
final class CourseRecord {
    /// Stable identity: "demo:<code>", "local:<uuid>" and later "canvas:<id>".
    @Attribute(.unique) var key: String
    var name: String
    var code: String
    var progress: Double
    var grade: String
    var createdAt: Date

    init(key: String, name: String, code: String, progress: Double = 0, grade: String = "–", createdAt: Date = .now) {
        self.key = key
        self.name = name
        self.code = code
        self.progress = progress
        self.grade = grade
        self.createdAt = createdAt
    }
}

/// Exists once the demo courses have been added, so deleting them all does not bring them back.
@Model
final class SeedMarker {
    var createdAt: Date = Date.now

    init() {}
}

@MainActor
final class CourseStore {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    /// False when the database on disk could not be opened and changes will be lost on quit.
    let isPersistent: Bool

    private init(container: ModelContainer, isPersistent: Bool) {
        self.container = container
        self.isPersistent = isPersistent
        seedIfNeeded()
    }

    static func live() -> CourseStore {
        let folder = URL.applicationSupportDirectory.appending(path: "Sno", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return try at(folder.appending(path: "Courses.store"))
        } catch {
            return inMemory(isPersistent: false)
        }
    }

    static func at(_ url: URL) throws -> CourseStore {
        let container = try ModelContainer(for: CourseRecord.self, SeedMarker.self,
                                           configurations: ModelConfiguration(url: url))
        return CourseStore(container: container, isPersistent: true)
    }

    static func inMemory(isPersistent: Bool = true) -> CourseStore {
        // An in-memory container for a fixed schema has nothing that can fail at run time.
        let container = try! ModelContainer(for: CourseRecord.self, SeedMarker.self,
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return CourseStore(container: container, isPersistent: isPersistent)
    }

    func courses() -> [Course] {
        records().map { record in
            let demo = MockData.courses.first { $0.id == record.key }
            return Course(id: record.key, name: record.name, code: record.code, progress: record.progress,
                          assignments: demo?.assignments ?? [], announcements: demo?.announcements ?? [],
                          grade: record.grade)
        }
    }

    /// Returns the key of the new course, or nil when the name is blank.
    @discardableResult
    func add(name: String, code: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let key = "local:\(UUID().uuidString)"
        context.insert(CourseRecord(key: key, name: name,
                                    code: code.trimmingCharacters(in: .whitespacesAndNewlines)))
        save()
        return key
    }

    /// A course from a service. An existing one is updated, never removed, since uploaded material hangs on the key.
    func addSynced(key: String, name: String, code: String) {
        if let record = records().first(where: { $0.key == key }) {
            record.name = name
            record.code = code
        } else {
            context.insert(CourseRecord(key: key, name: name, code: code))
        }
        save()
    }

    func delete(_ key: String) {
        records().filter { $0.key == key }.forEach(context.delete)
        save()
    }

    /// Restores the demo courses and leaves the user's own courses alone.
    func restoreDemoCourses() {
        let existing = Set(records().map(\.key))
        for (index, course) in MockData.courses.enumerated() where !existing.contains(course.id) {
            context.insert(CourseRecord(key: course.id, name: course.name, code: course.code,
                                        progress: course.progress, grade: course.grade,
                                        createdAt: Date(timeIntervalSince1970: Double(index))))
        }
        save()
    }

    private func records() -> [CourseRecord] {
        let descriptor = FetchDescriptor<CourseRecord>(sortBy: [SortDescriptor(\.createdAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    private func seedIfNeeded() {
        guard ((try? context.fetchCount(FetchDescriptor<SeedMarker>())) ?? 0) == 0 else { return }
        context.insert(SeedMarker())
        restoreDemoCourses()
    }

    private func save() {
        try? context.save()
    }
}
