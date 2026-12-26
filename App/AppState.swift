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

enum Overlay { case search, newTask, newCourse, clade, tutorial }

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

    // The real calendar.
    let calendarClient: CalendarClient
    private let defaults: UserDefaults
    var calendars: [CalendarInfo] = []
    /// The range of events read so far.
    var fetched: DateInterval?
    var calendarConnected = false {
        didSet { defaults.set(calendarConnected, forKey: "calendarConnected") }
    }
    var calendarRoles: [String: String] = [:] {
        didSet { defaults.set(calendarRoles, forKey: "calendarRoles") }
    }
    var calendarColors: [String: String] = [:] {
        didSet { defaults.set(calendarColors, forKey: "calendarColors") }
    }
    var calendarHeight = CalendarHeight.fit {
        didSet { defaults.set(calendarHeight.rawValue, forKey: "calendarHeight") }
    }
    /// Set when GitHub has a newer version than the running one.
    var update: Release?
    /// Whether real events may be sent to Claude. Nil until the student has been asked.
    var calendarToClaude: Bool? {
        didSet { defaults.set(calendarToClaude, forKey: "calendarToClaude") }
    }

    init(store: CourseStore? = nil, calendar: CalendarClient? = nil, defaults: UserDefaults? = nil) {
        // Tests run inside the app and must not see the student's calendar or settings.
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        calendarClient = calendar ?? (testing ? .none : .apple())
        self.defaults = defaults ?? (testing ? UserDefaults(suiteName: "SnoTests-\(UUID().uuidString)")! : .standard)
        calendarConnected = self.defaults.bool(forKey: "calendarConnected")
        calendarRoles = self.defaults.dictionary(forKey: "calendarRoles") as? [String: String] ?? [:]
        calendarColors = self.defaults.dictionary(forKey: "calendarColors") as? [String: String] ?? [:]
        theme = self.defaults.string(forKey: "theme").flatMap(ThemeChoice.init) ?? .automatic
        zoom = self.defaults.object(forKey: "zoomLevel") as? Double ?? 1
        tutorialSeen = self.defaults.bool(forKey: "tutorialSeen")
        aura = self.defaults.bool(forKey: "aura")
        reducedMotion = self.defaults.bool(forKey: "reducedMotion")
        calendarHeight = self.defaults.string(forKey: "calendarHeight").flatMap(CalendarHeight.init) ?? .fit
        calendarToClaude = self.defaults.object(forKey: "calendarToClaude") as? Bool
        let store = store ?? .live()
        self.store = store
        courses = store.courses()
        // Never demo events once the student has connected their own calendar.
        if calendarConnected { events = [] }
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

    // Appearance settings are not secrets, so UserDefaults is fine. Tests get their own, see `init`.
    var theme = ThemeChoice.automatic {
        didSet { defaults.set(theme.rawValue, forKey: "theme") }
    }
    /// What the student picks, where 1 is the standard size. `scale` is what gets drawn.
    var zoom = 1.0 {
        didSet { defaults.set(zoom, forKey: "zoomLevel") }
    }
    var tutorialSeen = false {
        didSet { defaults.set(tutorialSeen, forKey: "tutorialSeen") }
    }
    var scale: Double { zoom * 0.8 }
    var aura = false {
        didSet { defaults.set(aura, forKey: "aura") }
    }
    var reducedMotion = false {
        didSet { defaults.set(reducedMotion, forKey: "reducedMotion") }
    }

    /// `-displayName Student` as a launch argument hides the real name, e.g. for screenshots.
    let userName = UserDefaults.standard.string(forKey: "displayName")
        ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? ""

    /// Snø's expression fits the page the student is on.
    var mascotPose: MascotPose {
        switch page {
        case .dashboard: .greeting(hour: Swedish.calendar.component(.hour, from: .now))
        case .courses: .reading
        case .inbox: unreadCount > 0 ? .surprised : .welcoming
        case .calendar: .walking
        case .tasks: openTaskCount > 0 ? .determined : .cheering
        case .integrations: .running
        case .settings: .thinking
        case .notifications: .surprised
        case .profile: .calm
        }
    }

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

    /// Everything that touches the day, also events that started before it.
    func events(on day: Date) -> [EventItem] {
        let start = Swedish.calendar.startOfDay(for: day)
        let end = Swedish.calendar.date(byAdding: .day, value: 1, to: start)!
        return events.filter { $0.start < end && ($0.end > start || $0.start >= start) }.sorted { $0.start < $1.start }
    }

    func classHours(on day: Date) -> Double {
        let start = Swedish.calendar.startOfDay(for: day)
        let end = Swedish.calendar.date(byAdding: .day, value: 1, to: start)!
        return events(on: day).filter { $0.source == .timeEdit && !$0.allDay }
            .reduce(0) { $0 + max(0, min($1.end, end).timeIntervalSince(max($1.start, start))) / 3600 }
    }

    var deadlinesThisWeek: Int {
        let week = Swedish.calendar.dateInterval(of: .weekOfYear, for: .now)!
        return courses.flatMap(\.assignments).filter { week.contains($0.due) }.count
    }

    func reset() {
        store.restoreDemoCourses()
        courses = store.courses()
        tasks = MockData.tasks()
        if calendarConnected {
            Task { await refreshCalendar() }
        } else {
            events = MockData.events()
        }
        mails = MockData.mails()
        assistant = []
        services = MockData.services()
    }
}
