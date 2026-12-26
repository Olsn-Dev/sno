import Foundation

/// The parts of the Canvas connection that tests replace.
struct CanvasServices: Sendable {
    var client: CanvasClient
    var vault: TokenVault
    /// Where the last answer is kept, so that it shows without a network.
    var cache: URL

    static func live() -> CanvasServices {
        CanvasServices(client: .live(), vault: .keychain(),
                       cache: AppIdentity.folder.appending(path: "canvas.json"))
    }

    static func none() -> CanvasServices {
        CanvasServices(client: .none, vault: .memory(),
                       cache: URL.temporaryDirectory.appending(path: "SnoTests-canvas-\(UUID().uuidString).json"))
    }
}

extension AppState {
    /// Returns whether it worked. The token is saved only after Canvas has accepted it.
    @discardableResult
    func connectCanvas(address: String, token: String) async -> Bool {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let host = CanvasClient.host(from: address), !token.isEmpty else {
            canvasProblem = CanvasError.badAddress.errorDescription
            return false
        }
        canvasSyncing = true
        defer { canvasSyncing = false }
        do {
            try await canvasServices.client.verify(host: host)
            let snapshot = try await canvasServices.client.snapshot(host: host, token: token)
            guard canvasServices.vault.save(token) else {
                canvasProblem = String(localized: "Nyckeln gick inte att spara i Nyckelhanteraren.")
                return false
            }
            // A yes given for the calendar does not cover Canvas. Snø asks again.
            calendarToClaude = nil
            apply(snapshot)
            return true
        } catch {
            canvasProblem = error.localizedDescription
            return false
        }
    }

    func syncCanvas() async {
        guard let host = canvas?.host, !canvasSyncing, !awaitingPermissions else { return }
        guard let token = canvasServices.vault.load() else {
            canvasProblem = CanvasError.expired.errorDescription
            return
        }
        canvasSyncing = true
        defer { canvasSyncing = false }
        do {
            let snapshot = try await canvasServices.client.snapshot(host: host, token: token)
            // Disconnected while waiting.
            guard canvas != nil else { return }
            apply(snapshot)
        } catch {
            canvasProblem = error.localizedDescription
        }
    }

    private func apply(_ snapshot: CanvasSnapshot) {
        canvas = snapshot
        canvasProblem = nil
        try? FileManager.default.createDirectory(at: canvasServices.cache.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? JSONEncoder().encode(snapshot).write(to: canvasServices.cache, options: .atomic)
        for course in snapshot.courses where !dismissedCourses.contains(course.key) {
            store.addSynced(key: course.key, name: course.name, code: course.code)
        }
        reloadCourses()
    }

    /// Forgets the token and what was fetched. Courses with uploaded material stay.
    func disconnectCanvas() {
        canvasServices.vault.delete()
        try? FileManager.default.removeItem(at: canvasServices.cache)
        canvas = nil
        canvasProblem = nil
        for course in store.courses() where course.id.hasPrefix("canvas:") && !materialCourses.contains(course.id) {
            store.delete(course.id)
        }
        reloadCourses()
    }

    func loadCanvasCache() {
        canvas = (try? Data(contentsOf: canvasServices.cache))
            .flatMap { try? JSONDecoder().decode(CanvasSnapshot.self, from: $0) }
    }

    /// Which courses have uploaded files. Those are never hidden.
    func setMaterialCourses(_ keys: Set<String>) {
        guard !materialKnown || keys != materialCourses else { return }
        materialKnown = true
        materialCourses = keys
        keptCourses.formUnion(keys.filter { $0.hasPrefix("demo:") })
        reloadCourses()
    }

    /// The saved courses, with what Canvas says about them. In the app, and with Canvas connected, the made up
    /// demo content is gone, and demo courses show only if the student has put files in them.
    func reloadCourses() {
        let saved = store.courses()
        guard isLive || canvas != nil else {
            courses = saved
            return
        }
        courses = saved.compactMap { course in
            if let found = canvas?.courses.first(where: { $0.key == course.id }) {
                let assignments = found.assignments.compactMap { item -> Assignment? in
                    guard let due = item.due else { return nil }
                    return Assignment(title: item.title, due: due,
                                      status: item.graded ? .graded : item.submitted ? .submitted : .notStarted,
                                      grade: item.grade)
                }
                let done = found.assignments.count { $0.submitted || $0.graded }
                return Course(id: course.id, name: course.name, code: course.code,
                              progress: Double(done) / Double(max(1, found.assignments.count)),
                              assignments: assignments, announcements: found.announcements, grade: found.grade ?? "–")
            }
            if course.id.hasPrefix("demo:"), materialKnown,
               !materialCourses.contains(course.id), !keptCourses.contains(course.id) { return nil }
            return Course(id: course.id, name: course.name, code: course.code, progress: 0,
                          assignments: [], announcements: [], grade: "–")
        }
    }

    /// Deadlines from Canvas, drawn in the calendar.
    var canvasDeadlines: [EventItem] {
        guard let canvas else { return [] }
        return canvas.courses.filter { !dismissedCourses.contains($0.key) }.flatMap { course in
            course.assignments.compactMap { item in
                item.due.map {
                    EventItem(id: "canvas:\(item.id)", title: String(localized: "Inlämning: \(item.title)"),
                              location: course.name, start: $0.addingTimeInterval(-1800), end: $0, source: .canvas)
                }
            }
        }
    }

    /// The PDFs a Canvas course offers.
    func canvasFiles(courseKey: String) async throws -> [CanvasFile] {
        guard let canvas, let id = Int(courseKey.dropFirst("canvas:".count)),
              let token = canvasServices.vault.load() else { throw CanvasError.expired }
        return try await canvasServices.client.files(course: id, host: canvas.host, token: token)
    }

    /// Downloads one file to a temporary folder, under its own name. The caller removes the folder.
    func canvasDownload(_ file: CanvasFile) async throws -> URL {
        guard let canvas, let token = canvasServices.vault.load() else { throw CanvasError.expired }
        let data = try await canvasServices.client.download(file, host: canvas.host, token: token)
        let folder = URL.temporaryDirectory.appending(path: "sno-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var name = file.name.replacing("/", with: "-").replacing(":", with: "-")
        while name.hasPrefix(".") { name.removeFirst() }
        let url = folder.appending(path: name.isEmpty ? "fil.pdf" : name)
        try data.write(to: url)
        return url
    }
}
