import SwiftUI

enum Page: CaseIterable {
    case dashboard, courses, study, inbox, calendar, tasks, settings, notifications, profile

    static let tabs: [Page] = [.dashboard, .courses, .study, .inbox, .calendar, .tasks]

    var title: LocalizedStringKey {
        switch self {
        case .dashboard: "Dashboard"
        case .courses: "Kurser"
        case .study: "Plugg"
        case .inbox: "Inkorg"
        case .calendar: "Kalender"
        case .tasks: "Uppgifter"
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
    var courses: [Course]
    var tasks = MockData.tasks()
    /// Demo or calendar events. Canvas deadlines are added when read, so a calendar refresh cannot drop them.
    private var baseEvents = MockData.events()
    var events: [EventItem] {
        get { canvas == nil ? baseEvents : baseEvents.filter { $0.source != .canvas } + canvasDeadlines }
        set { baseEvents = newValue }
    }
    var mails = MockData.mails()
    var services = MockData.services()
    var selectedCourse: String?
    var showsIntegrations = false
    /// The two halves of the study page.
    var studyMode = StudyMode.course
    let store: CourseStore
    let mailClient: MailClient
    var mailConnected = false {
        didSet { defaults.set(mailConnected, forKey: "mailConnected") }
    }
    /// Whether subjects and senders may be sent to Claude. Nil until the student has been asked.
    var mailToClaude: Bool? {
        didSet { defaults.set(mailToClaude, forKey: "mailToClaude") }
    }
    var mailProblem: String?
    var mailSummary: String?
    let mailModel: LocalModel
    /// Verdicts by message id. Only the verdict is saved, never a subject or a text.
    var mailSorted: [String: SortedMail] = [:] {
        didSet { defaults.set(try? JSONEncoder().encode(mailSorted), forKey: "mailSorted") }
    }
    /// Senders the student has said are not advertising.
    var notAdSenders: Set<String> = [] {
        didSet { defaults.set(Array(notAdSenders), forKey: "notAdSenders") }
    }
    /// Messages the student has said need nothing.
    var handledMail: Set<String> = [] {
        didSet { defaults.set(Array(handledMail), forKey: "handledMail") }
    }
    var mailSorting = false
    var mailCalm = false
    /// The student's choice of school or private, by account name. An account not listed is decided by its address.
    var schoolAccounts: [String: Bool] = [:] {
        didSet { defaults.set(schoolAccounts, forKey: "schoolAccounts") }
    }
    var mailLoading = false
    var mailRead: Date?
    let canvasServices: CanvasServices
    var canvas: CanvasSnapshot?
    var canvasProblem: String?
    var canvasSyncing = false
    var materialCourses: Set<String> = []
    /// Synced courses the student has removed, which a new sync must not bring back.
    var dismissedCourses: Set<String> = [] {
        didSet { defaults.set(Array(dismissedCourses), forKey: "dismissedCourses") }
    }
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

    init(store: CourseStore? = nil, calendar: CalendarClient? = nil, defaults: UserDefaults? = nil,
         canvas canvasServices: CanvasServices? = nil, mail: MailClient? = nil,
         mailModel: LocalModel? = nil) {
        // Tests run inside the app and must not see the student's calendar or settings.
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        calendarClient = calendar ?? (testing ? .none : .apple())
        mailClient = mail ?? (testing ? .none : .live())
        self.mailModel = mailModel ?? (testing ? .none : .apple)
        self.canvasServices = canvasServices ?? (testing ? .none() : .live())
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
        dismissedCourses = Set(self.defaults.stringArray(forKey: "dismissedCourses") ?? [])
        // Never demo events once the student has connected their own calendar.
        if calendarConnected { events = [] }
        mailConnected = self.defaults.bool(forKey: "mailConnected")
        mailToClaude = self.defaults.object(forKey: "mailToClaude") as? Bool
        schoolAccounts = self.defaults.dictionary(forKey: "schoolAccounts") as? [String: Bool] ?? [:]
        mailSorted = self.defaults.data(forKey: "mailSorted")
            .flatMap { try? JSONDecoder().decode([String: SortedMail].self, from: $0) } ?? [:]
        notAdSenders = Set(self.defaults.stringArray(forKey: "notAdSenders") ?? [])
        handledMail = Set(self.defaults.stringArray(forKey: "handledMail") ?? [])
        if mailConnected { mails = [] }
        loadCanvasCache()
        if canvas != nil { reloadCourses() }
    }

    #if DEBUG
    func replaceCoursesForTesting(_ courses: [Course]) { self.courses = courses }
    #endif

    func addCourse(name: String, code: String) {
        guard let key = store.add(name: name, code: code) else { return }
        reloadCourses()
        selectedCourse = key
    }

    func deleteCourse(_ key: String) {
        if key.hasPrefix("canvas:") { dismissedCourses.insert(key) }
        store.delete(key)
        reloadCourses()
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
        case .inbox: mailCalm ? .sleeping : unreadCount > 0 ? .surprised : .welcoming
        case .calendar: .walking
        case .tasks: openTaskCount > 0 ? .determined : .cheering
        case .study: .determined
        case .settings: .thinking
        case .notifications: .surprised
        case .profile: .calm
        }
    }

    var openTaskCount: Int { tasks.filter { !$0.done }.count }
    var unreadCount: Int { mails.filter { $0.unread && !$0.archived && !$0.isAd }.count }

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
        reloadCourses()
        tasks = MockData.tasks()
        if calendarConnected {
            Task { await refreshCalendar() }
        } else {
            events = MockData.events()
        }
        if !mailConnected { mails = MockData.mails() }
        assistant = []
        services = MockData.services()
    }
}
