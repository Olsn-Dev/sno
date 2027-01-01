import AppKit
import SQLite3

/// Everything the student has made, in one zip. No keys, mail, connections or consents, and not encrypted.
struct Backup {
    let folder: URL

    enum Problem: LocalizedError {
        case write, invalid

        var errorDescription: String? {
            switch self {
            case .write: String(localized: "Säkerhetskopian kunde inte sparas.")
            case .invalid: String(localized: "Filen är inte en säkerhetskopia från Snø, eller så är den skadad.")
            }
        }
    }

    static let format = 1
    static let settingKeys = ["theme", "zoomLevel", TextSize.key, "aura", "reducedMotion", "calendarHeight", "calendarColors", "calendarRoles",
                              "cladeModel", "badges", "tutorialSeen", "focusMethod", "focusOwn", "ownTasks",
                              "keptCourses", "mascotStyle", Hours.key, "refreshLevels", AIProvider.key,
                              AntigravityCLI.modelKey, "webSearch", "drawFigures", ChatMemory.key, Resistance.key, SnowVoice.key, SnowAttitude.key,
                              "notchOn", "notchOpenDelay", "notchCloseDelay", "notchCloseAsOpen", "reminderLead", "handedIn"]
    private static let stores = ["Courses.store", "Study/Study.store"]
    private static let plain = ["tasks.json", "focus.json", "Study/Files", "Study/student.json"]
    private var files: FileManager { .default }
    /// Where a chosen backup waits until the next start.
    private var pending: URL { folder.appending(path: "Restore", directoryHint: .isDirectory) }

    func write(to zip: URL, defaults: UserDefaults) throws {
        let work = URL.temporaryDirectory.appending(path: "SnoBackup-\(UUID().uuidString)")
        defer { try? files.removeItem(at: work) }
        let root = work.appending(path: "Sno-backup")
        try files.createDirectory(at: root.appending(path: "Study"), withIntermediateDirectories: true)
        for name in Self.stores where files.fileExists(atPath: folder.appending(path: name).path) {
            // A copy that includes what is still only in the write-ahead log.
            let target = root.appending(path: name).path.replacingOccurrences(of: "'", with: "''")
            guard Self.run("VACUUM INTO '\(target)'", on: folder.appending(path: name)) != nil else { throw Problem.write }
        }
        for name in Self.plain where files.fileExists(atPath: folder.appending(path: name).path) {
            try files.copyItem(at: folder.appending(path: name), to: root.appending(path: name))
        }
        var settings: [String: Any] = [:]
        for key in Self.settingKeys { settings[key] = defaults.object(forKey: key) }
        try PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0)
            .write(to: root.appending(path: "settings.plist"))
        try Data("\(Self.format)".utf8).write(to: root.appending(path: "format"))
        // Made here first, so that an earlier copy of the same name survives a failure.
        let made = work.appending(path: "backup.zip")
        guard Self.ditto(["-c", "-k", "--keepParent", root.path, made.path]) else { throw Problem.write }
        if files.fileExists(atPath: zip.path) {
            _ = try files.replaceItemAt(zip, withItemAt: made)
        } else {
            try files.moveItem(at: made, to: zip)
        }
    }

    /// Checks the whole file before anything of it is kept.
    func prepareRestore(from zip: URL) throws {
        let work = URL.temporaryDirectory.appending(path: "SnoRestore-\(UUID().uuidString)")
        defer { try? files.removeItem(at: work) }
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        guard Self.ditto(["-x", "-k", zip.path, work.path]) else { throw Problem.invalid }
        let root = work.appending(path: "Sno-backup")
        guard (try? String(contentsOf: root.appending(path: "format"), encoding: .utf8)) == "\(Self.format)" else {
            throw Problem.invalid
        }
        let allowed = Set(Self.stores + Self.plain + ["Study", "settings.plist", "format"])
        for case let path as String in files.enumerator(atPath: root.path) ?? .init() {
            let type = try? files.attributesOfItem(atPath: root.appending(path: path).path)[.type] as? FileAttributeType
            guard type == .typeRegular || type == .typeDirectory,
                  allowed.contains(path) || path.hasPrefix("Study/Files/") || (path as NSString).lastPathComponent == ".DS_Store"
            else { throw Problem.invalid }
        }
        for name in Self.stores where files.fileExists(atPath: root.appending(path: name).path) {
            guard Self.run("PRAGMA integrity_check", on: root.appending(path: name)) == "ok" else { throw Problem.invalid }
        }
        try? files.removeItem(at: pending)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try files.moveItem(at: root, to: pending)
    }

    /// Run at start, before anything has opened the data. What was there before is kept beside it.
    func applyPendingRestore(defaults: UserDefaults, now: Date = .now) {
        guard files.fileExists(atPath: pending.path) else { return }
        let old = folder.appending(path: "Before-restore-\(Int(now.timeIntervalSince1970))")
        var moved: [(from: URL, to: URL)] = []
        func move(_ from: URL, _ to: URL) throws {
            try files.moveItem(at: from, to: to)
            moved.append((from, to))
        }
        do {
            try files.createDirectory(at: old.appending(path: "Study"), withIntermediateDirectories: true)
            try files.createDirectory(at: folder.appending(path: "Study"), withIntermediateDirectories: true)
            let beside = Self.stores.flatMap { [$0, $0 + "-wal", $0 + "-shm"] }
            for name in beside + Self.plain where files.fileExists(atPath: folder.appending(path: name).path) {
                try move(folder.appending(path: name), old.appending(path: name))
            }
            for name in Self.stores + Self.plain where files.fileExists(atPath: pending.appending(path: name).path) {
                try move(pending.appending(path: name), folder.appending(path: name))
            }
        } catch {
            // Everything goes back, so that the next try starts from the same place.
            for step in moved.reversed() { try? files.moveItem(at: step.to, to: step.from) }
            return
        }
        if let data = try? Data(contentsOf: pending.appending(path: "settings.plist")),
           let settings = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            // A yes to one AI is not a yes to another, see `AppState.aiProvider`.
            let provider = defaults.string(forKey: AIProvider.key) ?? AIProvider.claude.rawValue
            if let restored = settings[AIProvider.key] as? String, restored != provider {
                defaults.removeObject(forKey: "calendarToClaude")
                defaults.removeObject(forKey: "mailToClaude")
            }
            for key in Self.settingKeys {
                if let value = settings[key] { defaults.set(value, forKey: key) }
            }
        }
        try? files.removeItem(at: pending)
    }

    private static func ditto(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    /// The first column of the first row, "" when there is none, and nil when the statement failed.
    static func run(_ sql: String, on database: URL) -> String? {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        guard sqlite3_open_v2(database.path, &handle, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { return nil }
        sqlite3_busy_timeout(handle, 5000)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        switch sqlite3_step(statement) {
        case SQLITE_ROW: return sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? ""
        case SQLITE_DONE: return ""
        default: return nil
        }
    }
}
