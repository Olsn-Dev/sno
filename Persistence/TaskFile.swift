import Foundation

/// The student's own tasks, kept in one file on the Mac.
struct TaskFile: Sendable {
    let url: URL

    static var standard: TaskFile { TaskFile(url: URL.applicationSupportDirectory.appending(path: "Sno/tasks.json")) }

    /// A file that cannot be read is moved aside, never written over.
    func load() -> [TaskItem] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        if let tasks = try? JSONDecoder().decode([TaskItem].self, from: data) { return tasks }
        let aside = url.deletingPathExtension().appendingPathExtension("broken-\(UUID().uuidString).json")
        try? FileManager.default.moveItem(at: url, to: aside)
        return []
    }

    func save(_ tasks: [TaskItem]) {
        // Never write over a file that could not be read, also when moving it aside failed.
        if let old = try? Data(contentsOf: url), (try? JSONDecoder().decode([TaskItem].self, from: old)) == nil { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(tasks).write(to: url, options: .atomic)
    }
}
