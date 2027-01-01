import SwiftUI

/// What one course's plan says for today.
struct TodayStudy: Identifiable, Equatable {
    var id: String { courseKey }
    let courseKey: String
    let topics: [String]
    let isRehearsal: Bool
    var done = false
}

/// A sitting started from today's plan. It is kept until it is ended or Snø quits.
struct StudySession: Equatable, Identifiable {
    var id: String { courseKey + startedAt.description }
    let courseKey: String
    /// Saved at the start, since the plan is worked out again from how it goes.
    let topics: [String]
    let isRehearsal: Bool
    var topic: String
    let startedAt: Date
    /// Nil until the student has chosen how to study.
    var timed: Bool?
    /// Started from a level on the path, and not from today's plan.
    var isLevel = false
    /// Time studied in this sitting, to learn how long a level takes.
    var seconds = 0

    /// Each level has a chat of its own. A day of study uses the course's.
    var chatKey: String { isLevel ? Self.levelChat(courseKey, topic) : courseKey }

    static func levelChat(_ course: String, _ topic: String) -> String { "\(course)\u{1F}\(topic.lowercased())" }
}

/// How a sitting felt, in the student's own words. Saved with its course.
struct SessionNote: Codable, Equatable, Sendable, Identifiable {
    enum Feeling: String, Codable, CaseIterable, Sendable {
        case hard, okay, good

        var title: LocalizedStringKey {
            switch self {
            case .hard: "Svårt"
            case .okay: "Sådär"
            case .good: "Bra"
            }
        }

        /// Counted like an answer, so that the plan gives more time to what felt hard.
        var score: Double {
            switch self {
            case .hard: 0.2
            case .okay: 0.6
            case .good: 0.9
            }
        }
    }

    var id = UUID()
    var date: Date
    var topics: [String]
    var feeling: Feeling
    var text: String
}

extension StudyStore {
    func today(_ courseKey: String, exam: Date?, now: Date = .now) -> TodayStudy? {
        guard let day = plan(for: courseKey, exam: exam, now: now).first,
              Swedish.calendar.isDate(day.date, inSameDayAs: now), !day.topics.isEmpty || day.isRehearsal else { return nil }
        let done = doneTopics(courseKey, now)
        return TodayStudy(courseKey: courseKey, topics: done ?? heldTopics(courseKey, now: now) ?? day.topics, isRehearsal: day.isRehearsal, done: done != nil)
    }

    /// Today's topics as they were before a level test changed the plan. Nil when no test was taken today,
    /// or when the student has since set the day by hand.
    func heldTopics(_ courseKey: String, now: Date = .now) -> [String]? {
        let study = study(courseKey)
        let day = Swedish.calendar.startOfDay(for: now)
        guard let tested = study.tested, Swedish.calendar.isDate(tested, inSameDayAs: now), study.plan.fixed[day] == nil,
              let logged = study.days.first(where: { $0.date == day }), !logged.topics.isEmpty else { return nil }
        return logged.topics
    }

    /// A level only ticks off the day when everything planned for it is in the sitting or passed today.
    func countsAsDay(_ session: StudySession, exam: Date?, now: Date = .now) -> Bool {
        guard session.isLevel else { return true }
        let planned = today(session.courseKey, exam: exam, now: now)?.topics ?? []
        let passed = study(session.courseKey).passed
        return !planned.isEmpty && planned.allSatisfy { topic in
            session.topics.contains(topic)
                || passed[topic.lowercased()].map { Swedish.calendar.isDate($0, inSameDayAs: now) } == true
        }
    }

    /// `dayTopics` is what is ticked off, when the day held more than the sitting did.
    func saveNote(_ courseKey: String, _ note: SessionNote, ticksDay: Bool = true, dayTopics: [String]? = nil) {
        update(courseKey) {
            $0.sessions = Array(($0.sessions + [note]).suffix(100))
            for topic in note.topics { $0.record(topic: topic, score: note.feeling.score) }
        }
        if ticksDay { setDone(courseKey, note.date, true, topics: dayTopics ?? note.topics) }
    }
}

extension AppState {
    /// Ends the sitting, and the timer if the sitting used one.
    func endStudy(now: Date = .now) {
        if studySession?.timed != false { resetFocus(now: now) }
        studySession = nil
    }

    func beginStudy(_ today: TodayStudy, now: Date = .now) {
        selectedCourse = today.courseKey
        setStudyTool(.chat, for: today.courseKey)
        page = .courses
        // A timer that already runs counts for this course from now on.
        if focus.isRunning { focusCourse = today.courseKey }
        // Coming back to today's sitting keeps it. One from another day is over.
        if let session = studySession, session.courseKey == today.courseKey, !session.isLevel,
           Swedish.calendar.isDate(session.startedAt, inSameDayAs: now) { return }
        // A day that was put aside goes on. One from another day is over.
        if let paused = pausedSessions.first(where: { $0.courseKey == today.courseKey && !$0.isLevel }),
           Swedish.calendar.isDate(paused.pausedAt, inSameDayAs: now) {
            resumeStudy(paused, now: now)
            return
        }
        studySession = StudySession(courseKey: today.courseKey, topics: today.topics, isRehearsal: today.isRehearsal,
                                    topic: today.topics.first ?? "", startedAt: now)
    }

    /// Opens the chat before the exam for one level of the path.
    func beginLevel(_ topic: String, course: String, now: Date = .now) {
        selectedCourse = course
        setStudyTool(.chat, for: course)
        page = .courses
        if let session = studySession {
            if session.isLevel, session.courseKey == course, session.topic == topic { return }
            // Whatever was under way waits, so that nothing is lost by opening another level.
            pauseStudy(now: now)
        }
        // A timer that already runs counts for this course from now on.
        if focus.isRunning { focusCourse = course }
        if let paused = pausedLevel(topic, course: course) {
            resumeStudy(paused, now: now)
            return
        }
        studySession = StudySession(courseKey: course, topics: [topic], isRehearsal: false, topic: topic,
                                    startedAt: now, isLevel: true)
    }

    /// Opens a level with guided learning on, also when it was switched off in there. A new one Snø starts by itself.
    func beginGuidedLevel(_ topic: String, course: String, store: StudyStore, now: Date = .now) {
        beginLevel(topic, course: course, now: now)
        let chat = StudySession.levelChat(course, topic)
        if store.guides[chat] == nil, store.chats[chat]?.isEmpty == false, !store.resumeGuide(chat) {
            store.guides[chat] = GuideState(start: 0)
        }
    }

    /// Starts the focus timer for a course. A timer that already runs is left as it is and only changes course.
    func startStudyTimer(_ method: FocusMethod, course: String, now: Date = .now) {
        focusCourse = course
        guard !focus.isRunning else { return }
        // A new sitting starts from zero. The time before it is saved first.
        if focusMethod != method { focusMethod = method }
        resetFocus(now: now)
        toggleFocus(now: now)
    }
}

/// Above the chat during a sitting: what to study, how, and the way out.
struct SessionBar: View {
    let session: StudySession
    let onCards: () -> Void
    let onEnd: () -> Void
    /// Puts the sitting aside, to go on with later.
    let onPause: () -> Void
    /// Leaves without evaluating and without ticking anything off.
    let onCancel: () -> Void
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    var body: some View {
        Inset {
            HStack(spacing: 8) {
                Text(session.isRehearsal ? "Genrep: gör en övningstenta på tid" : session.isLevel ? "Nivå" : "Dagens pass")
                    .font(.app(14, .semibold))
                ForEach(session.topics, id: \.self) { topic in
                    Button { state.studySession?.topic = topic } label: {
                        Text(verbatim: topic).font(.app(12, .medium)).lineLimit(1)
                            .padding(.horizontal, 12).frame(height: 28)
                            .foregroundStyle(topic == session.topic ? Paint.onStrong : .ink)
                            .background(topic == session.topic ? Paint.strong : .surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(topic == session.topic ? .isSelected : [])
                }
                Spacer(minLength: 8)
                PillButton(title: "Flashcards", icon: "rectangle.on.rectangle", action: onCards)
                PillButton(title: "Avbryt", icon: "xmark", action: onCancel)
                    .help("Avbryt passet utan att bocka av något i planen")
                PillButton(title: "Fortsätt senare", icon: "pause.circle", action: onPause)
                    .help("Pausa passet. Klockan stannar och allt ligger kvar tills du öppnar det igen.")
                PillButton(title: "Avsluta passet", icon: "checkmark", style: .dark, action: onEnd)
            }
            if session.isLevel, let plan = store?.study(session.courseKey).levelPlans[session.topic.lowercased()] {
                LevelProgress(plan: plan)
            }
            if session.timed == nil && !state.focus.isRunning {
                HStack(spacing: 8) {
                    Text("Hur vill du plugga?").font(.app(12, .medium))
                    ForEach(FocusMethod.allCases, id: \.self) { method in
                        PillButton(title: LocalizedStringKey(method.name)) {
                            state.studySession?.timed = true
                            state.startStudyTimer(method, course: session.courseKey)
                        }
                    }
                    PillButton(title: "Utan timer") { state.studySession?.timed = false }
                }
            } else if session.timed != false {
                timer
            }
        }
    }

    private var timer: some View {
        HStack(spacing: 12) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let phase = state.focusPlan.phase(at: state.focus.elapsed(at: context.date))
                let left = Int(phase.left.rounded(.up))
                HStack(spacing: 8) {
                    Text(verbatim: String(format: "%d:%02d", left / 60, left % 60)).font(.app(22, .light)).monospacedDigit()
                    Text(phase.isWork ? "Fokus" : "Paus").font(.app(12)).foregroundStyle(Paint.muted)
                }
            }
            Text(verbatim: state.focusMethod.name).font(.app(11)).foregroundStyle(Paint.muted)
            PillButton(title: state.focus.isRunning ? "Pausa" : "Fortsätt", icon: state.focus.isRunning ? "pause" : "play") {
                state.focusCourse = session.courseKey
                state.toggleFocus()
            }
        }
    }
}

/// The end of a sitting: how did it feel?
struct ReflectionSheet: View {
    let session: StudySession
    let store: StudyStore
    var ticksDay = true
    var dayTopics: [String]?
    /// Called with true when the student wants to go on to the cards.
    let done: (Bool) -> Void
    @State private var feeling: SessionNote.Feeling?
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Mascot(pose: pose, size: 72)
                Text("Hur känns det som att det gick?").font(.app(18, .semibold))
            }
            HStack(spacing: 8) {
                ForEach(SessionNote.Feeling.allCases, id: \.self) { choice in
                    PillButton(title: choice.title, style: choice == feeling ? .dark : .light) { feeling = choice }
                }
            }
            if let feeling { Text(reply(feeling)).font(.app(12)).foregroundStyle(Paint.muted) }
            TextField("Något att komma ihåg till nästa gång?", text: $text, axis: .vertical)
                .snoField()
                .lineLimit(2...5)
            HStack(spacing: 10) {
                PillButton(title: "Hoppa över") { done(false) }
                Spacer()
                PillButton(title: "Spara") { save(); done(false) }.disabled(feeling == nil)
                PillButton(title: "Spara och testa mig", icon: "rectangle.on.rectangle", style: .dark) { save(); done(true) }
                    .disabled(feeling == nil)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private var pose: MascotPose {
        switch feeling {
        case .good: .cheering
        case .hard: .determined
        default: .thinking
        }
    }

    private func reply(_ feeling: SessionNote.Feeling) -> LocalizedStringKey {
        switch feeling {
        case .hard: "Det är så det känns när man lär sig. Jag ger de ämnena lite mer tid i planen."
        case .okay: "Bra jobbat. Ett par kort till gör att det sätter sig."
        case .good: "Snyggt! Testa dig på korten så ser vi att det sitter."
        }
    }

    private func save() {
        guard let feeling else { return }
        store.saveNote(session.courseKey, SessionNote(date: session.startedAt, topics: session.topics, feeling: feeling,
                                                      text: text.trimmingCharacters(in: .whitespacesAndNewlines)),
                       ticksDay: ticksDay, dayTopics: dayTopics)
    }
}

/// The cards of one course, limited to what was studied.
struct SessionCards: View {
    let courseKey: String
    let topics: [String]
    let topic: String
    let store: StudyStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Testa dig").font(.app(18, .semibold))
                Spacer()
                PillButton(title: "Klar") { dismiss() }
            }
            ScrollView { CardsView(courseKey: courseKey, store: store, only: topics, startTopic: topic) }
        }
        .padding(24)
        .frame(width: 620, height: 560)
    }
}

/// Today's levels in every course that has a plan, on the dashboard.
struct TodayStudyRows: View {
    let rows: [(item: TodayStudy, levels: [TodayLevel])]
    @Environment(AppState.self) private var state

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if rows.isEmpty {
                    Text("Ingen plan för i dag. Analysera gamla tentor under Plugg och välj ett tentadatum.")
                        .font(.app(12)).foregroundStyle(Paint.muted)
                }
                ForEach(rows, id: \.item.id) { row in
                    if let course = state.courses.first(where: { $0.id == row.item.courseKey }) {
                        courseRow(row.item, row.levels, course: course)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func courseRow(_ item: TodayStudy, _ levels: [TodayLevel], course: Course) -> some View {
        let done = levels.isEmpty ? item.done : levels.allSatisfy(\.cleared)
        return HStack(alignment: .top, spacing: 10) {
            EmblemView(badge: state.badge(for: course), size: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: course.name).font(.app(13, .medium)).lineLimit(1)
                if item.isRehearsal {
                    Text("Genrep: gör en övningstenta på tid").font(.app(11)).foregroundStyle(Paint.muted)
                }
                ForEach(levels) { level in
                    Button { state.beginLevel(level.topic, course: item.courseKey) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: level.cleared ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 11))
                                .foregroundStyle(level.cleared ? Paint.accent : Paint.muted)
                            Text(level.isRepeat ? "Repetera nivå \(level.number): \(level.topic)" : "Nivå \(level.number): \(level.topic)")
                                .font(.app(11)).multilineTextAlignment(.leading).lineLimit(2)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 4)
            CircleButton(icon: done ? "checkmark" : "play.fill",
                         label: done ? "Avbockat. Plugga igen" : "Börja plugga",
                         selected: done) { state.beginStudy(item) }
        }
    }
}
