import Foundation

/// The parts of the TickTick connection that tests replace.
struct TickTickServices: Sendable {
    var client: TickTickClient
    var vault: TokenVault

    static func live() -> TickTickServices {
        TickTickServices(client: .live(), vault: .keychain(service: "\(AppIdentity.id).ticktick", account: "ticktick-token"))
    }

    static func none() -> TickTickServices { TickTickServices(client: .none, vault: .memory()) }
}

extension AppState {
    /// Returns whether it worked. The key is saved only after TickTick has accepted it.
    @discardableResult
    func connectTickTick(token: String) async -> Bool {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, !tickTickSyncing else { return false }
        tickTickSyncing = true
        defer { tickTickSyncing = false }
        do {
            let fetched = try await fetchTickTick(token: token)
            guard tickTickServices.vault.save(token) else {
                tickTickProblem = String(localized: "Nyckeln gick inte att spara i Nyckelhanteraren.")
                return false
            }
            // A yes given earlier does not cover TickTick. Snø asks again.
            calendarToClaude = nil
            tickTickConnected = true
            apply(fetched)
            return true
        } catch {
            tickTickProblem = error.localizedDescription
            return false
        }
    }

    func refreshTickTick(asked: Bool = false) async {
        guard tickTickConnected, !tickTickSyncing, !awaitingPermissions else { return }
        if !asked, let read = tickTickRead, Date.now.timeIntervalSince(read) < 60 { return }
        guard let token = tickTickServices.vault.load() else {
            tickTickProblem = TickTickError.badToken.errorDescription
            return
        }
        tickTickSyncing = true
        defer { tickTickSyncing = false }
        do {
            for _ in 1...3 {
                let before = tickTickChanges
                let fetched = try await fetchTickTick(token: token)
                // Disconnected while waiting.
                guard tickTickConnected else { return }
                // Something was checked off or created in the meantime, so fetch again.
                guard before == tickTickChanges else { continue }
                apply(fetched)
                return
            }
        } catch is CancellationError {
        } catch {
            tickTickProblem = error.localizedDescription
        }
    }

    /// Forgets the key and TickTick's tasks. Tasks made in Snø stay, and nothing changes in TickTick.
    func disconnectTickTick() {
        tickTickServices.vault.delete()
        tickTickConnected = false
        tickTickLists = []
        tickTickShared = [:]
        tickTickSummary = nil
        tickTickList = nil
        tickTickProblem = nil
        tickTickRead = nil
        tickTickCompleting = []
        tasks.removeAll { $0.remote != nil }
    }

    private struct Fetched {
        let lists: [TickList]
        let open: [TickTask]
        let completed: [TickTask]
        /// The student's username in each shared list.
        let shared: [String: String]
    }

    private func fetchTickTick(token: String) async throws -> Fetched {
        let client = tickTickServices.client
        let week = Swedish.calendar.dateInterval(of: .weekOfYear, for: .now)!
        let lists = try await client.lists(token: token)
        let open = try await client.openTasks(token: token)
        let completed = try await client.completedTasks(since: week.start, until: week.end, token: token)
        // Who is in each list that has tasks, or that new ones go to. The inbox is private.
        var shared: [String: String] = [:]
        let used = Set((open + completed).map(\.projectId) + [tickTickList].compactMap(\.self))
        for list in used where !list.hasPrefix("inbox") {
            do {
                let members = try await client.members(of: list, token: token)
                if members.count > 1, let me = members.first(where: { $0.isSelf == true }) { shared[list] = me.username }
            } catch TickTickError.unexpected {
                // Not every list has members to tell about. Its tasks are shown.
            }
        }
        return Fetched(lists: lists, open: open, completed: completed, shared: shared)
    }

    /// Replaces TickTick's tasks with a complete answer. Tasks made in Snø are left alone.
    private func apply(_ fetched: Fetched) {
        // The inbox is not among the lists, but its id shows on the tasks in it.
        var lists = fetched.lists
        let inbox = (fetched.open + fetched.completed).first { $0.projectId.hasPrefix("inbox") }?.projectId
            ?? tickTickLists.first { $0.id.hasPrefix("inbox") }?.id
        if let inbox, !lists.contains(where: { $0.id == inbox }) {
            lists.insert(TickList(id: inbox, name: String(localized: "Inkorgen")), at: 0)
        }
        tickTickLists = lists
        tickTickShared = fetched.shared
        // Never picked for the student: a list may be shared with others.
        if !lists.contains(where: { $0.id == tickTickList && $0.isWritable }) { tickTickList = nil }
        let notes = Set(lists.filter { $0.kind == "NOTE" }.map(\.id))
        let names = Dictionary(lists.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let known = Dictionary(tasks.compactMap { task in task.remote.map { ($0.id, task) } },
                               uniquingKeysWith: { first, _ in first })
        var seen: Set<String> = []
        var remote: [TaskItem] = []
        var others = 0, unassigned = 0
        func add(_ found: TickTask, done: Bool) {
            guard found.kind != "NOTE", !notes.contains(found.projectId), seen.insert(found.id).inserted else { return }
            // In a shared list only what is assigned to the student is theirs.
            if let me = fetched.shared[found.projectId], found.assigneeUsername != me {
                guard found.assigneeUsername?.isEmpty != false else {
                    others += 1
                    return
                }
                guard tickTickUnassigned else {
                    unassigned += 1
                    return
                }
            }
            let finished = done || tickTickCompleting.contains(found.id)
            var task = TaskItem(title: found.title ?? "", due: TickTickClient.due(of: found))
            if let old = known[found.id] {
                task.id = old.id
                task.course = old.course
            }
            task.allDay = found.isAllDay
            task.remote = RemoteTask(id: found.id, projectId: found.projectId)
            task.tag = names[found.projectId]
            task.important = found.priority == 5
            task.done = finished
            task.completedAt = finished ? TickTickClient.date(found.completedTime) ?? known[found.id]?.completedAt ?? .now : nil
            remote.append(task)
        }
        fetched.open.forEach { add($0, done: false) }
        fetched.completed.forEach { add($0, done: true) }
        // Checked off in Snø this week but not in the answer. It still counts.
        let week = Swedish.calendar.dateInterval(of: .weekOfYear, for: .now)!
        for (id, task) in known where !seen.contains(id) && task.done && task.completedAt.map(week.contains) == true {
            remote.append(task)
        }
        tasks = tasks.filter { $0.remote == nil } + remote
        tickTickRead = .now
        tickTickSummary = String(localized: "Hämtade \(seen.count) uppgifter. Dolda: \(others) tilldelade andra, \(unassigned) utan tilldelning.")
        tickTickProblem = fetched.open.count >= TickTickClient.limit
            ? String(localized: "TickTick lämnar högst 200 öppna uppgifter åt gången. Alla kanske inte syns.") : nil
    }

    /// Creates a task made in Snø. A failure is never retried by itself, since that could make two.
    func sendToTickTick(_ id: UUID) async {
        guard let task = tasks.first(where: { $0.id == id }), task.remote == nil else { return }
        guard let list = tickTickList else {
            tickTickProblem = String(localized: "Uppgiften sparades bara i Snø. Välj en lista för nya uppgifter under Inställningar, Integrationer.")
            return
        }
        guard let token = tickTickServices.vault.load() else {
            tickTickProblem = TickTickError.badToken.errorDescription
            return
        }
        tickTickChanges += 1
        defer { tickTickChanges += 1 }
        do {
            let made = try await tickTickServices.client.create(title: task.title, list: list, due: task.due,
                                                                allDay: task.isAllDay, token: token)
            guard tickTickConnected, let index = tasks.firstIndex(where: { $0.id == id }) else { return }
            let remote = RemoteTask(id: made.id, projectId: made.projectId)
            var mine = tasks[index]
            mine.remote = remote
            mine.tag = tickTickLists.first { $0.id == made.projectId }?.name
            // A refresh in between may already have brought it in.
            tasks = tasks.filter { $0.id != id && $0.remote?.id != made.id } + [mine]
            tickTickProblem = nil
            // In a shared list an unassigned task would not count as the student's.
            if let me = tickTickShared[made.projectId] {
                do {
                    try await tickTickServices.client.assign(remote, to: me, token: token)
                } catch {
                    tickTickProblem = String(localized: "Uppgiften skapades men kunde inte tilldelas dig. Gör det i TickTick.")
                }
            }
            // Checked off while it was being created.
            if mine.done {
                tickTickCompleting.insert(remote.id)
                await completeInTickTick(remote)
            }
        } catch {
            tickTickProblem = String(localized: "Uppgiften finns i Snø, men det är oklart om den nådde TickTick. Titta där innan du lägger till den igen.")
        }
    }

    func completeInTickTick(_ remote: RemoteTask) async {
        tickTickChanges += 1
        defer { tickTickCompleting.remove(remote.id) }
        do {
            guard let token = tickTickServices.vault.load() else { throw TickTickError.badToken }
            try await tickTickServices.client.complete(remote, token: token)
            tickTickProblem = nil
            tickTickCompleting.remove(remote.id)
            tickTickChanges += 1
            // A repeating task moves on to its next date.
            await refreshTickTick(asked: true)
        } catch {
            tickTickChanges += 1
            if let index = tasks.firstIndex(where: { $0.remote?.id == remote.id }) {
                tasks[index].done = false
                tasks[index].completedAt = nil
            }
            tickTickProblem = String(localized: "Avbockningen nådde inte TickTick, så uppgiften är öppen igen.")
        }
    }
}
