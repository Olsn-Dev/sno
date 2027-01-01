import SwiftUI

enum Page: CaseIterable {
    case dashboard, courses, inbox, calendar, tasks, settings, notifications, profile

    static let tabs: [Page] = [.dashboard, .courses, .inbox, .calendar, .tasks]

    var title: LocalizedStringKey {
        switch self {
        case .dashboard: "Dashboard"
        case .courses: "Kurser"
        case .inbox: "Inkorg"
        case .calendar: "Kalender"
        case .tasks: "Uppgifter"
        case .settings: "Inställningar"
        case .notifications: "Notiser"
        case .profile: "Profil"
        }
    }
}

enum Overlay { case search, newTask, newCourse, clade, tutorial, suggestions, courseImport, taskImport }

@MainActor @Observable
final class AppState {
    var page: Page = .dashboard {
        didSet { if Page.remembered.contains(page) { defaults.set(String(describing: page), forKey: "lastPage") } }
    }
    var overlay: Overlay?
    /// After an update, until the student has read that macOS will ask again. Nothing that asks runs before that.
    var awaitingPermissions = false
    /// The general Snø's conversation, kept until Snø quits.
    var assistant: [AssistantTurn] = []
    var courses: [Course]
    var tasks = MockData.tasks() {
        didSet { taskFile?.save(tasks) }
    }
    /// Where the student's tasks are kept. Nil in tests, which show the example tasks instead.
    let taskFile: TaskFile?
    /// Demo or calendar events. Those of the calendar link are added when read, so that a refresh cannot drop them.
    private var baseEvents = MockData.events() {
        didSet { examEvents = nil }
    }
    /// The events whose titles say exam. Looked up once for each calendar, since every course asks while drawing.
    @ObservationIgnored private var examEvents: [EventItem]?
    var examCandidates: [EventItem] {
        // Read every time, so that a view still hears when one of the calendars changes.
        _ = baseEvents.count + feedEvents.count
        if let examEvents { return examEvents }
        // The last day to hand something in is never the exam, whatever it is called.
        let found = events.filter { $0.deadline == nil && LessonKind.isExam($0.title) }
        examEvents = found
        return found
    }
    var events: [EventItem] {
        get { feedEvents.isEmpty ? baseEvents : baseEvents + feedEvents }
        set { baseEvents = newValue }
    }
    var mails = MockData.mails()
    /// The courses page shows the study calendar instead of a course.
    var showsStudyWeek = false
    var selectedCourse: String? {
        didSet {
            defaults.set(selectedCourse, forKey: "selectedCourse")
            // Whoever picks a course wants to see it.
            showsStudyWeek = false
        }
    }
    var settingsGroup = SettingsGroup.look
    /// The two halves of the study page.
    /// The tabs the student had open, so that they are open again next time. See `OpenTabs.swift`.
    var studyTools: [String: String] = [:] {
        didSet { defaults.set(studyTools, forKey: "studyTools") }
    }
    /// The open section of the dashboard card. Nil until the student has picked one.
    var dashboardSection: String? {
        didSet { defaults.set(dashboardSection, forKey: "dashboardSection") }
    }
    var mailFilter = MailFilter.inbox {
        didSet { defaults.set(String(describing: mailFilter), forKey: "mailFilter") }
    }
    var studySession: StudySession? {
        didSet { PausedSession.keep(studySession, in: defaults) }
    }
    /// Sittings put aside to go on with later.
    var pausedSessions: [PausedSession] = [] {
        didSet { defaults.set(try? JSONEncoder().encode(pausedSessions), forKey: PausedSession.key) }
    }
    /// The halfway test of a sitting just picked up, until the study store has taken it.
    var restoredTest: (course: String, test: LevelTest)?
    /// Set by a next step, so that the cards open on that topic.
    var cardTopics: [String: String] = [:]
    let store: CourseStore
    let mailClient: MailClient
    var mailConnected = false {
        didSet { defaults.set(mailConnected, forKey: "mailConnected") }
    }
    /// Whether subjects and senders may be sent to the AI. Nil until the student has been asked.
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
    var mailCalm = false {
        didSet { defaults.set(mailCalm, forKey: "mailCalm") }
    }
    /// The student's choice of school or private, by account name. An account not listed is decided by its address.
    var schoolAccounts: [String: Bool] = [:] {
        didSet { defaults.set(schoolAccounts, forKey: "schoolAccounts") }
    }
    var mailLoading = false
    var mailRead: Date?
    let feedServices: CalendarFeedServices
    /// The calendar behind the student's private link, as last read.
    var feed: CalendarFeed? {
        didSet {
            feedEvents = feed?.items ?? []
            examEvents = nil
        }
    }
    /// Drawn with the rest of the calendar. Made once for each fetch, since the pages ask all the time.
    private(set) var feedEvents: [EventItem] = []
    /// The deadlines of the calendar link that the student has ticked off.
    var handedIn: Set<String> = [] {
        didSet { defaults.set(handedIn.sorted(), forKey: "handedIn") }
    }
    var feedProblem: String?
    var feedSyncing = false
    var materialCourses: Set<String> = []
    /// False until the study material has been read, so that nothing is hidden on a guess.
    var materialKnown = false
    /// Demo courses that have had files. They stay, also if the files are removed.
    var keptCourses: Set<String> = [] {
        didSet { defaults.set(Array(keptCourses), forKey: "keptCourses") }
    }
    let tickTickServices: TickTickServices
    var tickTickConnected = false {
        didSet { defaults.set(tickTickConnected, forKey: "tickTickConnected") }
    }
    /// The TickTick lists, and the one new tasks are put in.
    var tickTickLists: [TickList] = [] {
        didSet { defaults.set(try? JSONEncoder().encode(tickTickLists), forKey: "tickTickLists") }
    }
    /// The student's own username in each list that is shared with others.
    var tickTickShared: [String: String] = [:]
    /// In shared lists: also the tasks that nobody has been given.
    var tickTickUnassigned = false {
        didSet { defaults.set(tickTickUnassigned, forKey: "tickTickUnassigned") }
    }
    /// What the last fetch held, in numbers only.
    var tickTickSummary: String? {
        didSet { defaults.set(tickTickSummary, forKey: "tickTickSummary") }
    }
    var tickTickList: String? {
        didSet { defaults.set(tickTickList, forKey: "tickTickList") }
    }
    var tickTickProblem: String?
    var tickTickSyncing = false
    /// Goes up when a write to TickTick starts and ends. An answer fetched across one is out of date.
    var tickTickChanges = 0
    var tickTickRead: Date?
    /// Tasks being checked off right now, so that a refresh in between cannot reopen them.
    var tickTickCompleting: Set<String> = []
    /// Symbols and colours the student has chosen, by course or source.
    var badges: [String: Emblem] = [:] {
        didSet { defaults.set(try? JSONEncoder().encode(badges), forKey: "badges") }
    }
    var seenNotices: Set<String> = [] {
        didSet { defaults.set(Array(seenNotices), forKey: "seenNotices") }
    }
    /// True in the running app, which shows only the student's own data. Tests keep the examples.
    var isLive: Bool { taskFile != nil }
    /// Whether there is anything to say about submissions, grades and progress.
    var hasCourseData: Bool { !isLive }
    var coursesArePersistent: Bool { store.isPersistent }

    // The real calendar.
    let calendarClient: CalendarClient
    let defaults: UserDefaults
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
    /// Which AI answers. A yes to one company is not a yes to another, so a change asks again, and earlier
    /// answers are not sent along.
    var aiProvider = AIProvider.claude {
        didSet {
            guard aiProvider != oldValue else { return }
            defaults.set(aiProvider.rawValue, forKey: AIProvider.key)
            calendarToClaude = nil
            mailToClaude = nil
            assistant = []
        }
    }
    /// Whether real events may be sent to the AI. Nil until the student has been asked.
    var calendarToClaude: Bool? {
        didSet { defaults.set(calendarToClaude, forKey: "calendarToClaude") }
    }

    init(store: CourseStore? = nil, calendar: CalendarClient? = nil, defaults: UserDefaults? = nil,
         feed feedServices: CalendarFeedServices? = nil, mail: MailClient? = nil,
         mailModel: LocalModel? = nil, taskFile: TaskFile? = nil,
         tickTick: TickTickServices? = nil) {
        // Tests run inside the app and must not see the student's calendar or settings.
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        tickTickServices = tickTick ?? (testing ? .none() : .live())
        calendarClient = calendar ?? (testing ? .none : .apple())
        mailClient = mail ?? (testing ? .none : .live())
        self.taskFile = taskFile ?? (testing ? nil : .standard)
        self.mailModel = mailModel ?? (testing ? .none : .apple)
        self.feedServices = feedServices ?? (testing ? .none() : .live())
        self.defaults = defaults ?? (testing ? UserDefaults(suiteName: "SnoTests-\(UUID().uuidString)")! : .standard)
        calendarConnected = self.defaults.bool(forKey: "calendarConnected")
        calendarRoles = self.defaults.dictionary(forKey: "calendarRoles") as? [String: String] ?? [:]
        calendarColors = self.defaults.dictionary(forKey: "calendarColors") as? [String: String] ?? [:]
        theme = self.defaults.string(forKey: "theme").flatMap(ThemeChoice.init) ?? .automatic
        mascotStyle = self.defaults.string(forKey: "mascotStyle").flatMap(MascotStyle.init) ?? .viking
        zoom = self.defaults.object(forKey: "zoomLevel") as? Double ?? 1
        textSize = self.defaults.string(forKey: TextSize.key).flatMap(TextSize.init) ?? .normal
        tutorialSeen = self.defaults.bool(forKey: "tutorialSeen")
        remindersOn = self.defaults.bool(forKey: "remindersOn")
        dailyReminderOn = self.defaults.bool(forKey: "dailyReminderOn")
        reminderLead = self.defaults.integer(forKey: "reminderLead")
        handedIn = Set(self.defaults.stringArray(forKey: "handedIn") ?? [])
        notchOn = self.defaults.bool(forKey: "notchOn")
        notchFollowsMusic = self.defaults.bool(forKey: "notchFollowsMusic")
        notchOpenDelay = self.defaults.object(forKey: "notchOpenDelay") as? Double ?? 0.2
        notchCloseDelay = self.defaults.object(forKey: "notchCloseDelay") as? Double ?? 0.4
        notchCloseAsOpen = self.defaults.bool(forKey: "notchCloseAsOpen")
        focusFile = testing ? nil : .standard
        focusEntries = focusFile?.load() ?? []
        if !testing { reminderClient = .live }
        focusMethod = self.defaults.string(forKey: "focusMethod").flatMap(FocusMethod.init) ?? .pomodoro
        focusOwn = (self.defaults.array(forKey: "focusOwn") as? [Int]).flatMap(FocusPlan.init(stored:)) ?? .standardOwn
        aura = self.defaults.bool(forKey: "aura")
        reducedMotion = self.defaults.bool(forKey: "reducedMotion")
        calendarHeight = self.defaults.string(forKey: "calendarHeight").flatMap(CalendarHeight.init) ?? .fit
        aiProvider = self.defaults.string(forKey: AIProvider.key).flatMap(AIProvider.init) ?? .claude
        calendarToClaude = self.defaults.object(forKey: "calendarToClaude") as? Bool
        let store = store ?? .live()
        self.store = store
        courses = store.courses()
        // Never demo events in the app, or once the student has connected their own calendar.
        if isLive || calendarConnected { events = [] }
        mailConnected = self.defaults.bool(forKey: "mailConnected")
        mailCalm = mailConnected && self.defaults.bool(forKey: "mailCalm")
        mailToClaude = self.defaults.object(forKey: "mailToClaude") as? Bool
        schoolAccounts = self.defaults.dictionary(forKey: "schoolAccounts") as? [String: Bool] ?? [:]
        mailSorted = self.defaults.data(forKey: "mailSorted")
            .flatMap { try? JSONDecoder().decode([String: SortedMail].self, from: $0) } ?? [:]
        notAdSenders = Set(self.defaults.stringArray(forKey: "notAdSenders") ?? [])
        handledMail = Set(self.defaults.stringArray(forKey: "handledMail") ?? [])
        if isLive || mailConnected { mails = [] }
        badges = self.defaults.data(forKey: "badges")
            .flatMap { try? JSONDecoder().decode([String: Emblem].self, from: $0) } ?? [:]
        keptCourses = Set(self.defaults.stringArray(forKey: "keptCourses") ?? [])
        seenNotices = Set(self.defaults.stringArray(forKey: "seenNotices") ?? [])
        tickTickConnected = self.defaults.bool(forKey: "tickTickConnected")
        tickTickLists = self.defaults.data(forKey: "tickTickLists")
            .flatMap { try? JSONDecoder().decode([TickList].self, from: $0) } ?? []
        tickTickList = self.defaults.string(forKey: "tickTickList")
        tickTickUnassigned = self.defaults.object(forKey: "tickTickUnassigned") as? Bool ?? false
        tickTickSummary = self.defaults.string(forKey: "tickTickSummary")
        if let file = self.taskFile {
            tasks = file.load()
            // A yes given before the tasks were the student's own does not cover them. Snø asks again.
            if !self.defaults.bool(forKey: "ownTasks") {
                calendarToClaude = nil
                self.defaults.set(true, forKey: "ownTasks")
            }
        }
        if !testing { removeOldConnection() }
        loadFeed()
        reloadCourses()
        if !testing { noteVersion(Updates.currentVersion) }
        restoreTabs()
        pausedSessions = PausedSession.load(self.defaults)
        // A sitting that was under way when Snø quit can be picked up again.
        if let left = PausedSession.left(in: self.defaults) {
            pausedSessions.removeAll { $0.isSame(as: left) }
            pausedSessions.append(left)
            PausedSession.keep(nil, in: self.defaults)
        }
    }

    #if DEBUG
    func replaceCoursesForTesting(_ courses: [Course]) { self.courses = courses }
    #endif

    func addCourse(name: String, code: String) {
        guard let key = store.add(name: name, code: code) else { return }
        reloadCourses()
        selectedCourse = key
    }

    /// The course the student is asked about before it is removed.
    var courseToDelete: Course?

    func deleteCourse(_ key: String) {
        // A sitting or a timer for the course has nothing left to belong to.
        if studySession?.courseKey == key { studySession = nil }
        if focusCourse == key { focusCourse = nil }
        store.delete(key)
        pausedSessions.removeAll { $0.courseKey == key }
        reloadCourses()
        selectedCourse = nil
    }

    // Appearance settings are not secrets, so UserDefaults is fine. Tests get their own, see `init`.
    var theme = ThemeChoice.automatic {
        didSet { defaults.set(theme.rawValue, forKey: "theme") }
    }
    var mascotStyle = MascotStyle.viking {
        didSet { defaults.set(mascotStyle.rawValue, forKey: "mascotStyle") }
    }
    /// What the student picks, where 1 is the standard size. `scale` is what gets drawn.
    var zoom = 1.0 {
        didSet { defaults.set(zoom, forKey: "zoomLevel") }
    }
    var textSize = TextSize.normal {
        didSet { defaults.set(textSize.rawValue, forKey: TextSize.key) }
    }
    var focusMethod = FocusMethod.pomodoro {
        willSet { resetFocus() }
        didSet { defaults.set(focusMethod.rawValue, forKey: "focusMethod") }
    }
    /// Work, short break, long break and rounds, for the student's own method. In minutes.
    var focusOwn = FocusPlan.standardOwn {
        willSet { resetFocus() }
        didSet { defaults.set(focusOwn.stored, forKey: "focusOwn") }
    }
    var focus = FocusClock()
    /// The course the timer counts for, if any.
    var focusCourse: String? {
        willSet { logFocus() }
    }
    var focusEntries: [FocusEntry] = []
    @ObservationIgnored var focusFile: FocusFile?
    /// Work of the running clock that is already saved.
    @ObservationIgnored var focusLogged: TimeInterval = 0
    /// When the student last did something in a course, for the study time.
    @ObservationIgnored var lastStudied: Date?
    /// How far the sitting under way has been counted as study time.
    @ObservationIgnored var countedTo: Date?
    /// Reminders in macOS. Off until the student turns them on.
    /// The optional reminder of today's levels. Only used while reminders are on.
    var dailyReminderOn = false {
        didSet { defaults.set(dailyReminderOn, forKey: "dailyReminderOn") }
    }
    /// How many days ahead a hand-in or an exam is reminded of as well. 0 for the evening before only.
    var reminderLead = 0 {
        didSet { defaults.set(reminderLead, forKey: "reminderLead") }
    }
    var remindersOn = false {
        didSet { defaults.set(remindersOn, forKey: "remindersOn") }
    }
    var reminderProblem: String?
    @ObservationIgnored var reminderClient = ReminderClient.none
    @ObservationIgnored var reminderWork: Task<Void, Never>?
    @ObservationIgnored var reminderRound = 0
    @ObservationIgnored var focusBell: Task<Void, Never>?
    /// Snø at the notch. Off until the student turns it on.
    var notchOn = false {
        didSet { defaults.set(notchOn, forKey: "notchOn") }
    }
    /// The bars in the notch move with the sound itself. Off until asked for, since it takes a permission.
    var notchFollowsMusic = false {
        didSet { defaults.set(notchFollowsMusic, forKey: "notchFollowsMusic") }
    }
    /// Seconds the mouse rests on the notch before it opens, and away from the menu before it closes.
    var notchOpenDelay = 0.2 {
        didSet { defaults.set(notchOpenDelay, forKey: "notchOpenDelay") }
    }
    var notchCloseDelay = 0.4 {
        didSet { defaults.set(notchCloseDelay, forKey: "notchCloseDelay") }
    }
    var notchCloseAsOpen = false {
        didSet { defaults.set(notchCloseAsOpen, forKey: "notchCloseAsOpen") }
    }
    var notchClosingDelay: Double { notchCloseAsOpen ? notchOpenDelay : notchCloseDelay }
    var tutorialSeen = false {
        didSet { defaults.set(tutorialSeen, forKey: "tutorialSeen") }
    }
    var scale: Double { zoom * 0.8 }

    static let zoomLevels = [0.8, 0.9, 1.0, 1.1, 1.2]

    /// One step larger or smaller among the sizes in Settings.
    func stepZoom(_ step: Int) {
        let index = Self.zoomLevels.firstIndex { $0 >= zoom - 0.001 } ?? Self.zoomLevels.count - 1
        zoom = Self.zoomLevels[min(max(index + step, 0), Self.zoomLevels.count - 1)]
    }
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
        case .settings: .thinking
        case .notifications: .surprised
        case .profile: .calm
        }
    }

    var openTaskCount: Int { tasks.filter { !$0.done }.count }
    /// In the calm view only what needs something counts.
    var unreadCount: Int {
        mails.filter { $0.unread && !$0.archived && !$0.isAd && (!mailCalm || MailFilter.isCalm($0)) }.count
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
        return events(on: day).filter { ($0.source == .timeEdit || !countsLessons) && !$0.allDay }
            .reduce(0) { $0 + max(0, min($1.end, end).timeIntervalSince(max($1.start, start))) / 3600 }
    }

    /// Whether lessons can be told from the rest. Without a schedule calendar all booked time is counted.
    var countsLessons: Bool { !isLive || calendars.contains { role(of: $0) == .schedule } }

    var deadlinesThisWeek: Int {
        let week = Swedish.calendar.dateInterval(of: .weekOfYear, for: .now)!
        return courses.flatMap(\.assignments).filter { week.contains($0.due) }.count
    }

    var demoEvents: [EventItem] { isLive ? [] : MockData.events() }
    var demoMails: [MailThread] { isLive ? [] : MockData.mails() }

    func reset() {
        store.restoreDemoCourses()
        reloadCourses()
        // The student's own tasks are not demo data.
        if !isLive { tasks = MockData.tasks() }
        if calendarConnected {
            Task { await refreshCalendar() }
        } else {
            events = demoEvents
        }
        if !mailConnected { mails = demoMails }
        assistant = []
    }
}
