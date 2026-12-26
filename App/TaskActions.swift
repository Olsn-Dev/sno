import Foundation

extension AppState {
    /// A task typed without a time is for the whole day. With TickTick connected it is created there too.
    @discardableResult
    func addTask(_ title: String, due: Date = .now, allDay: Bool = true, course: String? = nil) -> Task<Void, Never>? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let task = TaskItem(title: trimmed, due: due, allDay: allDay, course: course)
        tasks.append(task)
        guard tickTickConnected else { return nil }
        return Task { await sendToTickTick(task.id) }
    }

    @discardableResult
    func toggleTask(_ id: UUID) -> Task<Void, Never>? {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return nil }
        // TickTick has no documented way to reopen a task, so Snø does not pretend to.
        if tasks[index].done, tasks[index].remote != nil {
            tickTickProblem = String(localized: "Vill du ångra? Öppna uppgiften igen i TickTick.")
            return nil
        }
        tasks[index].done.toggle()
        tasks[index].completedAt = tasks[index].done ? .now : nil
        guard let remote = tasks[index].remote, tickTickConnected else { return nil }
        tickTickCompleting.insert(remote.id)
        return Task { await completeInTickTick(remote) }
    }

    /// Tasks the student has put in the course, and TickTick tasks from a list named like it.
    func tasks(for course: Course) -> [TaskItem] {
        tasks.filter { task in
            if let chosen = task.course { return chosen == course.id }
            return task.tag?.localizedCaseInsensitiveContains(course.name) == true
        }
        .sorted(by: TaskItem.byDue)
    }

    /// Kept on this Mac, also for a TickTick task.
    func setCourse(_ course: String?, of id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].course = course
    }

    /// Only for tasks that live in Snø. TickTick's are removed in TickTick.
    func deleteTask(_ id: UUID) {
        tasks.removeAll { $0.id == id && $0.remote == nil }
    }
}
