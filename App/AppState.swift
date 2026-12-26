import SwiftUI

enum Page: CaseIterable {
    case dashboard, courses, inbox, calendar, tasks, integrations, settings, notifications, profile

    static let tabs: [Page] = [.dashboard, .courses, .inbox, .calendar, .tasks, .integrations]

    var title: LocalizedStringKey {
        switch self {
        case .dashboard: "Dashboard"
        case .courses: "Kurser"
        case .inbox: "Inkorg"
        case .calendar: "Kalender"
        case .tasks: "Uppgifter"
        case .integrations: "Integrationer"
        case .settings: "Inställningar"
        case .notifications: "Notiser"
        case .profile: "Profil"
        }
    }
}

enum Overlay { case search, newTask, newCourse, clade }

@MainActor @Observable
final class AppState {
    var page: Page = .dashboard
    var overlay: Overlay?
    /// The general Snø's conversation, kept until Snø quits.
    var assistant: [AssistantTurn] = []
    private(set) var courses: [Course]
    var tasks = MockData.tasks()
    var events = MockData.events()
    var mails = MockData.mails()
    var services = MockData.services()
    var selectedCourse: String?
    private let store: CourseStore
    var coursesArePersistent: Bool { store.isPersistent }

    init(store: CourseStore? = nil) {
        let store = store ?? .live()
        self.store = store
        courses = store.courses()
    }

    #if DEBUG
    func replaceCoursesForTesting(_ courses: [Course]) { self.courses = courses }
    #endif

    func addCourse(name: String, code: String) {
        guard let key = store.add(name: name, code: code) else { return }
        courses = store.courses()
        selectedCourse = key
    }

    func deleteCourse(_ key: String) {
        store.delete(key)
        courses = store.courses()
        selectedCourse = nil
    }

    // Appearance settings are not secrets, so UserDefaults is fine.
    var theme: ThemeChoice = ThemeChoice(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .automatic {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme") }
    }
    var zoom: Double = UserDefaults.standard.object(forKey: "zoom") as? Double ?? 0.80 {
        didSet { UserDefaults.standard.set(zoom, forKey: "zoom") }
    }
    var aura: Bool = UserDefaults.standard.object(forKey: "aura") as? Bool ?? true {
        didSet { UserDefaults.standard.set(aura, forKey: "aura") }
    }
    var reducedMotion: Bool = UserDefaults.standard.bool(forKey: "reducedMotion") {
        didSet { UserDefaults.standard.set(reducedMotion, forKey: "reducedMotion") }
    }

    /// `-displayName Student` as a launch argument hides the real name, e.g. for screenshots.
    let userName = UserDefaults.standard.string(forKey: "displayName")
        ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? ""

    var openTaskCount: Int { tasks.filter { !$0.done }.count }
    var unreadCount: Int { mails.filter { $0.unread && !$0.archived }.count }

    func toggleTask(_ id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].done.toggle()
        tasks[index].completedAt = tasks[index].done ? .now : nil
    }

    func addTask(_ title: String, due: Date = .now) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        tasks.append(TaskItem(title: trimmed, due: due))
    }

    func events(on day: Date) -> [EventItem] {
        events.filter { Swedish.calendar.isDate($0.start, inSameDayAs: day) }.sorted { $0.start < $1.start }
    }

    func classHours(on day: Date) -> Double {
        events(on: day).filter { $0.source == .timeEdit }
            .reduce(0) { $0 + $1.end.timeIntervalSince($1.start) / 3600 }
    }

    var deadlinesThisWeek: Int {
        let week = Swedish.calendar.dateInterval(of: .weekOfYear, for: .now)!
        return courses.flatMap(\.assignments).filter { week.contains($0.due) }.count
    }

    func reset() {
        store.restoreDemoCourses()
        courses = store.courses()
        tasks = MockData.tasks()
        events = MockData.events()
        mails = MockData.mails()
        assistant = []
        services = MockData.services()
    }
}
