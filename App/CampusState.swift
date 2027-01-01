import Foundation

/// The parts of the Campus connection that tests replace.
struct CampusServices: Sendable {
    var client: CampusClient
    var vault: TokenVault
    /// Where the last answer is kept, so that it shows without a network.
    var cache: URL

    static func live() -> CampusServices {
        CampusServices(client: .live(), vault: .keychain(),
                       cache: AppIdentity.folder.appending(path: "campus.json"))
    }

    static func none() -> CampusServices {
        CampusServices(client: .none, vault: .memory(),
                       cache: URL.temporaryDirectory.appending(path: "SnoTests-campus-\(UUID().uuidString).json"))
    }
}

extension AppState {
    /// Returns whether it worked. The token is saved only after Campus has accepted it.
    @discardableResult
    func connectCampus(address: String, token: String) async -> Bool {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let host = CampusClient.host(from: address), !token.isEmpty else {
            campusProblem = CampusError.badAddress.errorDescription
            return false
        }
        campusSyncing = true
        defer { campusSyncing = false }
        do {
            try await campusServices.client.verify(host: host)
            let snapshot = try await campusServices.client.snapshot(host: host, token: token)
            guard campusServices.vault.save(token) else {
                campusProblem = String(localized: "Nyckeln gick inte att spara i Nyckelhanteraren.")
                return false
            }
            // A yes given for the calendar does not cover Campus. Snø asks again.
            calendarToClaude = nil
            campusKeyLeft = false
            apply(snapshot)
            return true
        } catch {
            campusProblem = error.localizedDescription
            return false
        }
    }

    func syncCampus() async {
        guard let host = campus?.host, !campusSyncing, !awaitingPermissions else { return }
        guard let token = campusServices.vault.load() else {
            campusProblem = CampusError.expired.errorDescription
            return
        }
        campusSyncing = true
        defer { campusSyncing = false }
        do {
            let snapshot = try await campusServices.client.snapshot(host: host, token: token)
            // Disconnected while waiting.
            guard campus != nil else { return }
            apply(snapshot)
        } catch {
            campusProblem = error.localizedDescription
        }
    }

    private func apply(_ snapshot: CampusSnapshot) {
        campus = snapshot
        campusProblem = nil
        try? FileManager.default.createDirectory(at: campusServices.cache.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? JSONEncoder().encode(snapshot).write(to: campusServices.cache, options: .atomic)
        for course in snapshot.courses where !dismissedCourses.contains(course.key) {
            if campusLinks[course.key] == nil { campusLinks[course.key] = ownCourse(for: course) }
            // Shown in the student's own course, which keeps its name, material and plan.
            if let own = campusLinks[course.key], own != course.key { continue }
            store.addSynced(key: course.key, name: course.name, code: course.code)
        }
        reloadCourses()
    }

    /// The student's own course with the same code, when there is exactly one.
    private func ownCourse(for found: CampusCourse) -> String? {
        func plain(_ text: String) -> String { text.uppercased().filter { $0.isLetter || $0.isNumber } }
        let names = [plain(found.code), plain(found.name)]
        let fitting = store.courses().filter { course in
            let code = plain(course.code)
            return !course.id.hasPrefix("campus:") && !course.id.hasPrefix("demo:")
                && code.count >= 5 && names.contains { $0.contains(code) }
        }
        return fitting.count == 1 ? fitting[0].id : nil
    }

    /// Where a Campus course is shown. Nil when the student has hidden it.
    func campusPlace(of key: String) -> String? {
        dismissedCourses.contains(key) ? nil : campusLinks[key] ?? key
    }

    /// Shows a Campus course in one of the student's own, on its own, or with nil not at all.
    func placeCampus(_ key: String, in course: String?) {
        guard let found = campus?.courses.first(where: { $0.key == key }) else { return }
        campusLinks[key] = course
        if course == nil { dismissedCourses.insert(key) } else { dismissedCourses.remove(key) }
        if course == key {
            store.addSynced(key: key, name: found.name, code: found.code)
        } else if !materialCourses.contains(key) {
            store.delete(key)
        }
        reloadCourses()
    }

    func turnOffCampus() {
        if campus != nil || campusServices.vault.load() != nil { disconnectCampus() }
        campusOn = false
    }

    /// Forgets the token and what was fetched. Courses with uploaded material stay.
    func disconnectCampus() {
        campusServices.vault.delete()
        try? FileManager.default.removeItem(at: campusServices.cache)
        campus = nil
        campusProblem = nil
        campusLinks = [:]
        campusKeyLeft = true
        for course in store.courses() where course.id.hasPrefix("campus:") && !materialCourses.contains(course.id) {
            store.delete(course.id)
        }
        reloadCourses()
    }

    func loadCampusCache() {
        campus = (try? Data(contentsOf: campusServices.cache))
            .flatMap { try? JSONDecoder().decode(CampusSnapshot.self, from: $0) }
    }

    /// Which courses have uploaded files. Those are never hidden.
    func setMaterialCourses(_ keys: Set<String>) {
        guard !materialKnown || keys != materialCourses else { return }
        materialKnown = true
        materialCourses = keys
        keptCourses.formUnion(keys.filter { $0.hasPrefix("demo:") })
        reloadCourses()
    }

    /// The saved courses, with what Campus says about them. In the app, and with Campus connected, the made up
    /// demo content is gone, and demo courses show only if the student has put files in them.
    func reloadCourses() {
        let saved = store.courses()
        guard isLive || campus != nil else {
            courses = saved
            return
        }
        courses = saved.compactMap { course in
            let found = campus?.courses.filter { campusPlace(of: $0.key) == course.id } ?? []
            if !found.isEmpty {
                let all = found.flatMap(\.assignments)
                let assignments = all.compactMap { item -> Assignment? in
                    guard let due = item.due else { return nil }
                    return Assignment(title: item.title, due: due,
                                      status: item.graded ? .graded : item.submitted ? .submitted : .notStarted,
                                      grade: item.grade)
                }
                let done = all.count { $0.submitted || $0.graded }
                return Course(id: course.id, name: course.name, code: course.code,
                              progress: Double(done) / Double(max(1, all.count)),
                              assignments: assignments, announcements: found.flatMap(\.announcements),
                              grade: found.compactMap(\.grade).first ?? "–")
            }
            if course.id.hasPrefix("demo:"), materialKnown,
               !materialCourses.contains(course.id), !keptCourses.contains(course.id) { return nil }
            return Course(id: course.id, name: course.name, code: course.code, progress: 0,
                          assignments: [], announcements: [], grade: "–")
        }
    }

    /// Deadlines from Campus, drawn in the calendar.
    var campusDeadlines: [EventItem] {
        guard let campus else { return [] }
        return campus.courses.filter { !dismissedCourses.contains($0.key) }.flatMap { course in
            let name = courses.first { $0.id == campusPlace(of: course.key) }?.name ?? course.name
            return course.assignments.compactMap { item in
                item.due.map {
                    EventItem(id: "campus:\(item.id)", title: String(localized: "Inlämning: \(item.title)"),
                              location: name, start: $0.addingTimeInterval(-1800), end: $0, source: .campus)
                }
            }
        }
    }

    /// The PDFs a Campus course offers.
    func campusFiles(courseKey: String) async throws -> [CampusFile] {
        guard let campus, let id = Int(courseKey.dropFirst("campus:".count)),
              let token = campusServices.vault.load() else { throw CampusError.expired }
        return try await campusServices.client.files(course: id, host: campus.host, token: token)
    }

    /// Downloads one file to a temporary folder, under its own name. The caller removes the folder.
    func campusDownload(_ file: CampusFile) async throws -> URL {
        guard let campus, let token = campusServices.vault.load() else { throw CampusError.expired }
        let data = try await campusServices.client.download(file, host: campus.host, token: token)
        let folder = URL.temporaryDirectory.appending(path: "sno-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var name = file.name.replacing("/", with: "-").replacing(":", with: "-")
        while name.hasPrefix(".") { name.removeFirst() }
        let url = folder.appending(path: name.isEmpty ? "fil.pdf" : name)
        try data.write(to: url)
        return url
    }
}
