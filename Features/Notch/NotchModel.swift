import SwiftUI

enum NotchMode: Equatable {
    /// Nothing shows, but for the timer beside the notch while it runs.
    case closed, menu, reading, tasks, courses
    case message(String, MascotPose = .worried)
    /// Snø has something to say.
    case peek(Nudge)
    /// A task being written, a card to repeat, a file over the notch and a question about the screen.
    case typing, card, drop, ask
    /// A picture for the chat the student is in.
    case chat

    /// A scan and its answer stay until the student is done with them.
    var stays: Bool { self != .closed && self != .menu }

    /// One for each look, whatever it says.
    var key: String {
        if case .message = self { return "message" }
        if case .peek = self { return "peek" }
        return String(describing: self)
    }
}

struct NotchCard: Equatable {
    let courseKey: String
    let courseName: String
    let card: Flashcard

    /// What Snø was wrong about with certainty comes first, and then what has waited longest.
    static func first(of due: [NotchCard]) -> NotchCard? {
        due.min { ($0.card.sure == true) != ($1.card.sure == true) ? $0.card.sure == true : $0.card.due < $1.card.due }
    }
}

enum NotchDrop {
    static func pdfs(in urls: [URL]) -> [URL] { urls.filter { $0.isFileURL && $0.pathExtension.lowercased() == "pdf" } }
}

/// What a marked part of the screen is for.
enum NotchPurpose { case tasks, courses, question, chat }

struct NotchTask: Identifiable {
    let id = UUID()
    let title: String
    let due: Date
    let allDay: Bool
    var picked = true
}

@MainActor @Observable
final class NotchModel {
    var mode = NotchMode.closed
    /// While the student marks a part of the screen.
    @ObservationIgnored var picking = false
    var tasks: [NotchTask] = []
    var course: String?
    var courses: [CourseScan.Found] = []
    var picked: Set<String> = []
    var draft = ""
    var card: NotchCard?
    var cardShown = false
    var cardGraded = false
    var files: [URL] = []
    let ask = NotchAsk()
    let chat = NotchChat()
    let music = NotchMusic()

    let state: AppState
    let study: StudyStore?
    /// Brings the main window back.
    @ObservationIgnored var openMain: () -> Void = {}
    @ObservationIgnored weak var nudger: NotchNudger?

    init(state: AppState, study: StudyStore?) {
        self.state = state
        self.study = study
    }

    func close() {
        mode = .closed
        tasks = []
        courses = []
        draft = ""
        card = nil
        files = []
        ask.clear()
        chat.clear()
    }

    /// Whether the shape reaches out beside the notch while it is closed.
    var ears: Bool { state.focus.isRunning || music.playing }

    /// The one answer to how large the shape is, for what is drawn and for what takes clicks.
    func size(_ geometry: NotchGeometry) -> CGSize {
        let rows: Int = switch mode {
        case .tasks: tasks.count
        case .drop: files.isEmpty ? 0 : state.courses.count
        default: courses.count
        }
        return NotchView.size(mode, geometry: geometry, rows: rows, ears: ears, music: music.track != nil,
                              started: ask.started, chat: chat.step)
    }

    // MARK: A task in one's own words

    var typed: TaskText? {
        draft.trimmingCharacters(in: .whitespaces).isEmpty ? nil : TaskText.read(draft, courses: state.courses)
    }

    func saveTyped() {
        guard let task = typed else { return }
        state.addTask(task.title, due: task.due, allDay: task.allDay, course: task.course)
        saved()
    }

    /// The main window schedules reminders while it is open, and it may be closed.
    private func saved() {
        if state.remindersOn { state.scheduleReminders(state.reminders(study: study)) }
        close()
    }

    // MARK: A card

    func nextCard(now: Date = .now) {
        let due = state.courses.flatMap { course in
            (study?.study(course.id).dueCards(at: now) ?? []).map {
                NotchCard(courseKey: course.id, courseName: course.name, card: $0)
            }
        }
        cardShown = false
        cardGraded = false
        card = NotchCard.first(of: due)
        mode = card == nil ? .message(String(localized: "Inga kort att repetera just nu."), .calm) : .card
    }

    func revealCard() {
        guard let card else { return }
        cardShown = true
        state.studied(card.courseKey)
    }

    func grade(_ grade: Flashcard.Grade) {
        guard let card, let study, !cardGraded else { return }
        let exam = state.examDate(for: card.courseKey, chosen: study.study(card.courseKey).examDate)
        study.review(courseKey: card.courseKey, card: card.card.id, grade, exam: exam)
        state.studied(card.courseKey)
        cardGraded = true
    }

    // MARK: A dropped file

    func dropped(_ urls: [URL]) {
        files = NotchDrop.pdfs(in: urls)
        if files.isEmpty {
            mode = .message(String(localized: "Jag kan bara ta emot PDF-filer."))
        } else if state.courses.isEmpty {
            files = []
            mode = .message(String(localized: "Lägg till en kurs först, så kan jag spara filen där."))
        } else {
            mode = .drop
        }
    }

    func addFiles(to course: Course) {
        guard let study, !files.isEmpty else { return }
        let urls = files
        files = []
        mode = .message(String(localized: "Läser in …"), .reading)
        Task {
            var problems: [String] = []
            for url in urls {
                do {
                    try await study.add(pdfAt: url, courseKey: course.id)
                } catch {
                    problems.append(MaterialCard.describe(error, url.lastPathComponent))
                }
            }
            // Closed in the meantime, so nothing is said.
            guard case .message = mode else { return }
            let added = urls.count - problems.count
            if problems.isEmpty {
                mode = .message(urls.count == 1 ? String(localized: "Filen ligger nu i \(course.name).")
                    : String(localized: "Filerna ligger nu i \(course.name)."), .cheering)
            } else if added > 0 {
                mode = .message(String(localized: "\(added) av \(urls.count) filer lades till. \(problems[0])"))
            } else {
                mode = .message(problems[0])
            }
        }
    }

    func scan(_ purpose: NotchPurpose) {
        guard !picking else { return }
        picking = true
        // Out of the way while the student marks the screen.
        mode = .closed
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            let outcome = await ScreenRegion.pick()
            picking = false
            switch outcome {
            case .cancelled:
                // Back to what was being written.
                if purpose == .chat { mode = .chat }
            case .notAllowed:
                mode = .message(String(localized: "Tillåt Snø under Systeminställningar, Integritet och säkerhet, Skärminspelning. Starta sedan om appen."))
            case .picture(let data):
                if purpose == .chat {
                    chat.add([SolutionImages.jpeg(of: data)].compactMap { $0 })
                    mode = .chat
                } else if purpose == .question {
                    show(picture: data)
                } else {
                    await read(data, forCourses: purpose == .courses)
                }
            }
        }
    }

    /// The marked part is shown first. It is sent only when the student says so.
    func show(picture: Data) {
        ask.clear()
        ask.picture = SolutionImages.jpeg(of: picture)
        mode = ask.picture == nil ? .message(String(localized: "Bilden kunde inte läsas.")) : .ask
    }

    func read(_ data: Data, forCourses: Bool) async {
        mode = .reading
        let lines = (try? await CourseScan.lines(in: data)) ?? []
        // Closed while it was read.
        guard mode == .reading else { return }
        if forCourses { show(CourseScan.courses(in: lines)) } else { show(TaskScan.tasks(in: lines)) }
    }

    private func show(_ found: [TaskText]) {
        tasks = found.map { NotchTask(title: $0.title, due: $0.due, allDay: $0.allDay) }
        course = state.courses.first { $0.id == state.selectedCourse }?.id
        mode = found.isEmpty ? .message(String(localized: "Jag hittade inga uppgifter med datum i bilden.")) : .tasks
    }

    private func show(_ found: [CourseScan.Found]) {
        courses = found.filter { !exists($0) }
        picked = Set(courses.map(\.id))
        mode = found.isEmpty ? .message(String(localized: "Jag hittade inga kurskoder i bilden."))
            : courses.isEmpty ? .message(String(localized: "Alla kurser i bilden finns redan.")) : .courses
    }

    private func exists(_ course: CourseScan.Found) -> Bool {
        state.courses.contains { $0.code.caseInsensitiveCompare(course.code) == .orderedSame }
    }

    func saveTasks() {
        for task in tasks where task.picked {
            state.addTask(task.title, due: task.due, allDay: task.allDay, course: course)
        }
        saved()
    }

    func saveCourses() {
        for found in courses where picked.contains(found.id) && !exists(found) {
            state.addCourse(name: found.name, code: found.code)
        }
        close()
    }
}
