import AppKit

/// Looks now and then whether there is something for Snø to say, and takes the answer.
@MainActor
final class NotchNudger {
    private let state: AppState
    private let study: StudyStore?
    private let model: NotchModel
    private var ticking: Task<Void, Never>?
    private var dismissing: Task<Void, Never>?
    private var phase: Int?
    private var cleared: Date?
    private var ticks = 0
    /// Where the black shape is, so that a bubble the mouse rests on stays.
    var shape: () -> CGRect = { .zero }

    static let logKey = "notchNudges"

    private var log: NudgeLog {
        get { state.defaults.data(forKey: Self.logKey).flatMap { try? JSONDecoder().decode(NudgeLog.self, from: $0) } ?? NudgeLog() }
        set { state.defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.logKey) }
    }

    init(state: AppState, study: StudyStore?, model: NotchModel) {
        self.state = state
        self.study = study
        self.model = model
    }

    func start() {
        cleared = lastCleared
        phase = nil
        ticks = 0
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                self?.tick()
            }
        }
    }

    func stop() {
        ticking?.cancel()
        dismissing?.cancel()
    }

    // MARK: Looking

    private var lastCleared: Date? {
        guard let study else { return nil }
        return state.courses.flatMap { course in
            let saved = study.study(course.id)
            return saved.levelDays + saved.passed.values
        }.max()
    }

    private func tick() {
        ticks += 1
        let now = Date.now.addingTimeInterval(pretend)
        let cheer = clearedNudge(), turn = focusNudge(now: .now)
        guard model.mode == .closed, !model.picking, !log.isQuiet(at: now) else { return }
        if let nudge = cheer ?? turn {
            if !inFullScreen() { show(nudge, now: now) }
        } else if ticks % 15 == 0, !away, let nudge = NudgeRules.next(facts(now: now), log: log), !inFullScreen() {
            var said = log
            said.say(nudge, at: now)
            log = said
            show(nudge, now: now)
        }
    }

    #if DEBUG
    /// `-notchHour 16` as a launch argument makes it that hour today, to try what is said then.
    private let pretend: TimeInterval = {
        let hour = UserDefaults.standard.integer(forKey: "notchHour")
        guard hour > 0, let then = Swedish.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: .now) else { return 0 }
        return then.timeIntervalSinceNow
    }()
    #else
    private let pretend: TimeInterval = 0
    #endif

    /// Nobody to tell when the Mac has been left alone for a while.
    private var away: Bool {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) > 300
    }

    private func clearedNudge() -> Nudge? {
        let latest = lastCleared
        defer { cleared = latest }
        guard let latest, latest > (cleared ?? .distantPast) else { return nil }
        let streak = study?.streak(state.courses.map(\.id)) ?? 0
        return Nudge(id: "cheer", kind: .cheer, title: String(localized: "Snyggt, nivån är klarad!"),
                     detail: streak > 1 ? String(localized: "\(streak) dagar i rad.") : String(localized: "Så börjar en streak."))
    }

    private func focusNudge(now: Date) -> Nudge? {
        guard state.focus.isRunning else {
            phase = nil
            return nil
        }
        let current = state.focusPlan.phase(at: state.focus.elapsed(at: now))
        defer { phase = current.number }
        guard let phase, phase != current.number else { return nil }
        let minutes = Int(current.length / 60)
        return Nudge(id: "focus", kind: .focus,
                     title: current.isWork ? String(localized: "Pausen är slut") : String(localized: "Dags för paus"),
                     detail: current.isWork ? String(localized: "\(minutes) min fokus nu.")
                        : String(localized: "Res på dig i \(minutes) min."))
    }

    private func facts(now: Date) -> NudgeRules.Facts {
        var facts = NudgeRules.Facts(now: now)
        facts.lessons = state.events.filter { $0.source == .timeEdit && !$0.allDay }
            .map { NudgeRules.Lesson(title: $0.title, place: $0.location, start: $0.start, end: $0.end) }
        facts.items = Overview.items(state: state, study: study, now: now)
        facts.remindersOn = state.remindersOn
        facts.clearedToday = lastCleared.map { Swedish.calendar.isDate($0, inSameDayAs: now) } ?? false
        // Snø in front means the student is in the app.
        facts.studying = state.focus.isRunning || NSApp.isActive
            || state.lastStudied.map { now.timeIntervalSince($0) < AppState.longestPause } == true
        facts.courses = state.courses.map { ($0.id, $0.name) }
        facts.suggestion = study.flatMap { state.studySuggestion(study: $0, now: now) }
        if let paused = state.pausedSessions.max(by: { $0.pausedAt < $1.pausedAt }),
           let course = state.courses.first(where: { $0.id == paused.courseKey }) {
            facts.paused = NudgeRules.Paused(course: paused.courseKey, name: course.name, topic: paused.topic,
                                             isLevel: paused.isLevel, at: paused.pausedAt)
        }
        return facts
    }

    private func inFullScreen() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let screen = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        return windows.contains { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
                  window[kCGWindowLayer as String] as? Int == 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return false }
            return NudgeRules.fillsScreen(frame, screen: screen.frame.size, topInset: screen.safeAreaInsets.top)
        }
    }

    // MARK: Showing

    func show(_ nudge: Nudge, now: Date = .now) {
        model.mode = .peek(nudge)
        dismissing?.cancel()
        dismissing = Task { [weak self] in
            var left = nudge.tellsOnly ? 8 : 25
            while left > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.model.mode == .peek(nudge) else { return }
                // Not while it is being read.
                if !self.shape().contains(NSEvent.mouseLocation) { left -= 1 }
            }
            self?.model.close()
        }
    }

    // MARK: Answers

    func go(_ nudge: Nudge) {
        model.close()
        switch nudge.action {
        case .none:
            return
        case .tasks:
            state.page = .tasks
        case .study(let course):
            if let study { state.startStudying(course, store: study) }
        case .resume(let course, let topic, let isLevel):
            guard let paused = state.pausedSessions.first(where: {
                $0.courseKey == course && $0.isLevel == isLevel && (!isLevel || $0.topic == topic)
            }) else { return }
            state.selectedCourse = course
            state.setStudyTool(.chat, for: course)
            state.page = .courses
            if state.studySession != nil { state.pauseStudy() }
            state.resumeStudy(paused)
        }
        model.openMain()
    }

    func later(_ nudge: Nudge) {
        var said = log
        said.later(nudge, at: .now.addingTimeInterval(pretend))
        log = said
        model.close()
    }

    func notToday() {
        var said = log
        said.notToday(at: .now.addingTimeInterval(pretend))
        log = said
        model.close()
    }

    var isQuiet: Bool { log.isQuiet(at: .now) }

    func quiet(forTheDay: Bool, now: Date = .now) {
        var said = log
        if forTheDay { said.quietForTheDay(at: now) } else { said.quietUntil = now.addingTimeInterval(3600) }
        log = said
        model.close()
    }

    func speakAgain() {
        var said = log
        said.quietUntil = .distantPast
        log = said
        model.close()
    }
}

extension AppState {
    /// What there is to study today. A plan decides: its rest days and finished days are left in peace. A
    /// course without a plan is only suggested when no course has one.
    func studySuggestion(study: StudyStore, now: Date = .now) -> (key: String, name: String, planned: Bool)? {
        var anyPlanned = false
        for course in courses {
            let exam = examDate(for: course.id, chosen: study.study(course.id).examDate, now: now)
            guard study.isPlanned(course.id, exam: exam, now: now) else { continue }
            anyPlanned = true
            if let today = study.today(course.id, exam: exam, now: now), !today.done,
               study.levels(for: course.id, exam: exam, now: now).contains(where: { !study.isPassed(course.id, $0) }) {
                return (course.id, course.name, true)
            }
        }
        guard !anyPlanned, let course = courses.first else { return nil }
        return (course.id, course.name, false)
    }
}
