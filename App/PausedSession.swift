import Foundation

/// A sitting put aside to go on with later. It is kept until it is picked up again, also when Snø has quit.
struct PausedSession: Codable, Equatable {
    let courseKey: String
    let topics: [String]
    let isRehearsal: Bool
    let topic: String
    var timed: Bool?
    let isLevel: Bool
    let pausedAt: Date
    var seconds: Int?
    /// How far the timer had come, when the sitting used one.
    var elapsed: TimeInterval = 0
    var method: String?
    /// A final test that was halfway.
    var test: LevelTest?
    /// Paused by itself because the Mac was left alone.
    var idle: Bool?

    static let key = "pausedSessions"
    private static let activeKey = "activeSession"

    init(_ session: StudySession, at date: Date) {
        courseKey = session.courseKey
        topics = session.topics
        isRehearsal = session.isRehearsal
        topic = session.topic
        timed = session.timed
        isLevel = session.isLevel
        pausedAt = date
        seconds = session.seconds
    }

    /// Written down while the sitting runs, in case Snø is closed without warning.
    static func keep(_ session: StudySession?, in defaults: UserDefaults) {
        if let session, let data = try? JSONEncoder().encode(PausedSession(session, at: .now)) {
            defaults.set(data, forKey: activeKey)
        } else {
            defaults.removeObject(forKey: activeKey)
        }
    }

    static func left(in defaults: UserDefaults) -> PausedSession? {
        defaults.data(forKey: activeKey).flatMap { try? JSONDecoder().decode(PausedSession.self, from: $0) }
    }

    static func load(_ defaults: UserDefaults) -> [PausedSession] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([PausedSession].self, from: $0) } ?? []
    }

    /// The same level, or the course's day of study.
    func isSame(as other: PausedSession) -> Bool {
        courseKey == other.courseKey && isLevel == other.isLevel && (!isLevel || topic == other.topic)
    }
}

extension AppState {
    func pausedLevel(_ topic: String, course: String) -> PausedSession? {
        pausedSessions.first { $0.courseKey == course && $0.isLevel && $0.topic == topic }
    }

    /// Puts the sitting aside. The clock stops, and the time away is not study time.
    func pauseStudy(test: LevelTest? = nil, idle: Bool = false, now: Date = .now) {
        // What the timer has counted so far belongs to the sitting.
        logFocus(now: now)
        guard let session = studySession else { return }
        var paused = PausedSession(session, at: now)
        paused.idle = idle ? true : nil
        if let test, test.topic == session.topic, test.results == nil, !test.questions.isEmpty { paused.test = test }
        // A timer that runs for something else is left alone.
        if session.timed != false, focusCourse == session.courseKey, focus.elapsed(at: now) > 0 {
            paused.elapsed = focus.elapsed(at: now)
            paused.method = focusMethod.rawValue
            resetFocus(now: now)
        }
        pausedSessions.removeAll { $0.isSame(as: paused) }
        pausedSessions.append(paused)
        studySession = nil
        lastStudied = nil
    }

    /// Goes on where the sitting was left, with its timer running again.
    func resumeStudy(_ paused: PausedSession, now: Date = .now) {
        pausedSessions.removeAll { $0.isSame(as: paused) }
        studySession = StudySession(courseKey: paused.courseKey, topics: paused.topics, isRehearsal: paused.isRehearsal,
                                    topic: paused.topic, startedAt: now, timed: paused.timed, isLevel: paused.isLevel,
                                    seconds: paused.seconds ?? 0)
        restoredTest = paused.test.map { (paused.courseKey, $0) }
        guard let method = paused.method.flatMap(FocusMethod.init), !focus.isRunning else { return }
        focusCourse = paused.courseKey
        focusMethod = method
        resetFocus(now: now)
        focus.before = paused.elapsed
        // The time before the pause is already saved.
        focusLogged = focusPlan.worked(upTo: paused.elapsed)
        toggleFocus(now: now)
    }
}
