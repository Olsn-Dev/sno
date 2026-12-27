import CryptoKit
import Foundation

extension StudyStore {
    func exam(_ id: UUID, in courseKey: String) -> AnalysedExam? {
        analysedExams(for: courseKey).first { $0.id == id }
    }

    /// The task's pages as text, and which of them to send as images.
    func taskContent(_ exam: AnalysedExam, number: String) -> (text: String, pages: [Int], task: ExamTask)? {
        guard let task = exam.tasks.first(where: { ExamGrading.number(of: $0) == number }) else { return nil }
        let all = pages(of: exam.id)
        let range = ExamGrading.pages(for: task, among: exam.tasks, pageCount: all.count)
        let text = range.map { "Page \($0):\n\(all[$0 - 1])" }.joined(separator: "\n\n")
        return (String(text.prefix(12_000)), Array(range.prefix(3)), task)
    }

    /// What the task, or one of its parts, is worth. Nil for a part whose points the exam does not clearly give.
    func taskPoints(_ exam: AnalysedExam, number: String, part: String) -> Double? {
        guard let content = taskContent(exam, number: number) else { return nil }
        return part.isEmpty ? content.task.points : ExamGrading.points(forPart: part.lowercased(), in: content.text)
    }

    /// Grades one task, or one part of it, from an uploaded exam.
    @discardableResult
    func gradeExamTask(courseKey: String, examID: UUID, number: String, part: String, solution: String, files: [URL],
                       answerKey: UUID?, maxPoints: Double?, model: ClaudeModel) async -> Bool {
        await perform(courseKey, "grade") {
            guard let exam = exam(examID, in: courseKey), let content = taskContent(exam, number: number) else {
                throw CoachError.unconfirmed
            }
            let images = try await solutionImages(files, solution: solution)
            let label = "\(exam.title), uppgift \(number)\(part.lowercased())"
            let only = part.isEmpty ? "" : " Grade only part \(part.lowercased()) of it, nothing else."
            var result = try await verdict(
                courseKey: courseKey,
                task: "Task \(number) of the exam, on the pages below.\(only)\n\n\(content.text)",
                solution: solution, images: images, taskImages: (file(for: examID), content.pages),
                key: answerKey.map { keyContent($0, task: content.text, number: number) },
                maxPoints: maxPoints, model: model)
            result.task = label
            result.topic = content.task.topic
            result.attachmentsWereCut = SolutionImages.exceedsLimit(files)
            update(courseKey) {
                $0.gradings.insert(result, at: 0)
                $0.record(topic: result.topic, score: result.score)
                $0.remember(result, task: content.text)
            }
        }
    }

    /// Turns attached files into pages and guesses which tasks each page answers. Runs on the Mac only.
    func solutionPages(_ files: [URL], exam: AnalysedExam) async -> (pages: [SolutionPage], unread: [String]) {
        let valid = Set(exam.tasks.map(ExamGrading.number))
        var pages: [SolutionPage] = []
        var unread: [String] = []
        var previous: Set<String> = []
        for file in files {
            // Every page is read. The limit on images is per request.
            let images = await Task.detached { SolutionImages.jpegs(from: file, maxPages: 60) }.value
            if images.isEmpty { unread.append(file.lastPathComponent) }
            for (index, image) in images.enumerated() {
                let found = ExamGrading.headings(in: await TextReader.lines(in: image), valid: valid).map(\.number)
                let name = images.count > 1 ? "\(file.lastPathComponent), \(index + 1)" : file.lastPathComponent
                pages.append(SolutionPage(name: name, image: image, tasks: found.isEmpty ? previous : Set(found)))
                // A page without a heading continues the last task on the page before it.
                if let last = found.last { previous = [last] }
            }
        }
        return (pages, unread)
    }

    private func fingerprint(_ images: [Data], key: UUID?) -> String {
        var hasher = SHA256()
        images.forEach { hasher.update(data: $0) }
        hasher.update(data: Data((key?.uuidString ?? "").utf8))
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// The tasks that would be sent to Claude now, one request each.
    func tasksToSend(courseKey: String, exam: AnalysedExam, pages: [SolutionPage], answerKey: UUID?) -> [String] {
        let done = study(courseKey).attempts[exam.id.uuidString]?.results ?? [:]
        return taskNumbers(exam).filter { number in
            let images = pages.filter { $0.tasks.contains(number) }.map(\.image)
            guard !images.isEmpty else { return false }
            return done[number]?.grading?.points == nil || done[number]?.fingerprint != fingerprint(images, key: answerKey)
        }
    }

    /// Tasks that count as not solved: no page now, and nothing graded earlier.
    func unsolvedTasks(courseKey: String, exam: AnalysedExam, pages: [SolutionPage]) -> [String] {
        let done = study(courseKey).attempts[exam.id.uuidString]?.results ?? [:]
        return taskNumbers(exam).filter { number in
            done[number]?.grading == nil && !pages.contains { $0.tasks.contains(number) }
        }
    }

    func taskNumbers(_ exam: AnalysedExam) -> [String] {
        var seen: Set<String> = []
        return exam.tasks.map(ExamGrading.number).filter { seen.insert($0).inserted }
    }

    /// One request per solved task. Each is saved when done, and an earlier result stays until a new one arrives.
    /// With `only`, that task is graded again even if nothing has changed.
    func gradeWholeExam(courseKey: String, examID: UUID, pages: [SolutionPage], answerKey: UUID?, model: ClaudeModel,
                        only: String? = nil) async {
        stopRequested.remove(courseKey)
        await perform(courseKey, "exam") {
            guard let exam = exam(examID, in: courseKey), ExamGrading.hasClearNumbers(exam.tasks) else {
                throw CoachError.unconfirmed
            }
            let waiting = only.map { number in pages.contains { $0.tasks.contains(number) } ? [number] : [] }
                ?? tasksToSend(courseKey: courseKey, exam: exam, pages: pages, answerKey: answerKey)
            if only == nil {
                let unsolved = unsolvedTasks(courseKey: courseKey, exam: exam, pages: pages)
                update(courseKey) { study in
                    for number in unsolved {
                        study.attempts[examID.uuidString, default: ExamAttempt()].results[number] = .init()
                    }
                    // A task that now has pages is no longer unsolved, even if grading it fails.
                    for number in waiting where study.attempts[examID.uuidString]?.results[number]?.grading == nil {
                        study.attempts[examID.uuidString, default: ExamAttempt()].results[number] = nil
                    }
                }
            }
            for number in waiting {
                if stopRequested.contains(courseKey) { break }
                guard let content = taskContent(exam, number: number) else { continue }
                let images = pages.filter { $0.tasks.contains(number) }.map(\.image)
                let sent = Array(images.prefix(SolutionImages.limit))
                var result = try await verdict(
                    courseKey: courseKey,
                    task: "Task \(number) of the exam, on the pages below. The solution pages may also show other "
                        + "tasks; grade only task \(number).\n\n\(content.text)",
                    solution: "", images: sent, taskImages: (file(for: examID), content.pages),
                    key: answerKey.map { keyContent($0, task: content.text, number: number) },
                    maxPoints: content.task.points, model: model)
                result.task = "\(exam.title), uppgift \(number)"
                result.topic = content.task.topic
                result.attachmentsWereCut = images.count > sent.count
                update(courseKey) {
                    $0.attempts[examID.uuidString, default: ExamAttempt()].results[number] =
                        .init(grading: result, fingerprint: fingerprint(images, key: answerKey))
                    $0.record(topic: result.topic, score: result.score)
                    $0.remember(result, task: content.text)
                }
            }
        }
    }
}
