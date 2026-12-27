import SwiftUI

/// The plan as a path with one level for each topic and the rehearsal at the end. Every level is open.
struct LevelMapView: View {
    let courseKey: String
    let store: StudyStore
    let exam: Date
    @Environment(AppState.self) private var state
    /// Read so that the map is redrawn when the setting changes.
    @AppStorage(StudyStore.refreshKey) private var refreshes = true
    /// The level whose card is shown. The rehearsal has no topic.
    @State private var opened: Level?
    @State private var position = ScrollPosition()
    @State private var choosing = false

    private struct Level: Identifiable, Equatable {
        var id: String { topic ?? "" }
        let number: Int
        let topic: String?
    }

    private static let step: CGFloat = 108
    /// How far to the side each level lies, as a share of the swing. It repeats.
    private static let sway: [CGFloat] = [0, 0.7, 1, 0.7, 0, -0.7, -1, -0.7]

    var body: some View {
        let topics = store.levels(for: courseKey, exam: exam)
        let today = store.today(courseKey, exam: exam)
        let levels = topics.enumerated().map { Level(number: $0.offset + 1, topic: $0.element) }
            + [Level(number: topics.count + 1, topic: nil)]
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Klarade nivåer: \(topics.count { store.isPassed(courseKey, $0) }) av \(topics.count)")
                    .font(.app(12)).foregroundStyle(Paint.muted)
                readiness
                Spacer()
                PillButton(title: LocalizedStringKey(store.study(courseKey).approach.map { String(localized: "Upplägg: \($0.name)") }
                                                     ?? String(localized: "Välj upplägg")),
                           icon: "slider.horizontal.3") { choosing = true }
            }
            GeometryReader { geometry in
                let middle = geometry.size.width / 2
                let swing = min(170, max(0, middle - 130))
                let points = levels.indices.map { index in
                    CGPoint(x: middle + Self.sway[index % Self.sway.count] * swing, y: Self.step * CGFloat(index) + 46)
                }
                    ScrollView {
                        ZStack(alignment: .topLeading) {
                            trail(points).stroke(Paint.ink.opacity(0.18),
                                                 style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [1, 14]))
                            ForEach(Array(levels.enumerated()), id: \.element.id) { index, level in
                                node(level, today: today, waits: level.id == todays(levels, today))
                                    .position(points[index])
                            }
                        }
                        .frame(width: geometry.size.width, height: Self.step * CGFloat(levels.count) + 10)
                    }
                    .scrollIndicators(.never)
                    .scrollPosition($position)
                    // Opens at what is next: today's first level left, or else the first not cleared.
                    .task(id: todays(levels, today)) {
                        let next = todays(levels, today)
                            ?? levels.first { $0.topic.map { !store.isPassed(courseKey, $0) } ?? true }?.id
                        // The map has no size yet on the first pass, and a jump made then is lost.
                        try? await Task.sleep(for: .milliseconds(150))
                        guard !Task.isCancelled, let index = levels.firstIndex(where: { $0.id == next }) else { return }
                        // The level before it stays in sight above.
                        position.scrollTo(y: max(0, points[index].y - Self.step - 46))
                    }
            }
        }
        .sheet(isPresented: $choosing) { ApproachSheet(courseKey: courseKey, store: store, exam: exam) }
        .task(id: courseKey) {
            store.logPlan(courseKey, exam: exam)
            if store.study(courseKey).levels.isEmpty { store.saveLevels(courseKey, exam: exam) }
        }
    }

    /// How much of what usually comes on the exam the student manages. Click it for the details.
    private var readiness: some View {
        let share = store.examStatus(courseKey, exam: exam).readiness
        return Button { state.setStudyTool(.status, for: courseKey) } label: {
            HStack(spacing: 8) {
                Text("Tentaredo").font(.app(12, .medium))
                Capsule().fill(Paint.ink.opacity(0.18))
                    .frame(width: 80, height: 6)
                    .overlay(alignment: .leading) { Capsule().fill(Paint.accent).frame(width: 80 * share) }
                Text(share, format: .percent.precision(.fractionLength(0))).font(.app(12, .bold)).monospacedDigit()
            }
            .padding(.horizontal, 12).frame(height: 30)
            .background(Paint.inset, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Hur stor del av det som brukar komma på tentan du klarar")
    }

    private func todays(_ levels: [Level], _ today: TodayStudy?) -> String? {
        guard let today else { return nil }
        if today.isRehearsal { return today.done ? nil : levels.last?.id }
        let open = store.todayLevels(today, exam: exam).first { !$0.cleared }?.topic
        return levels.first { $0.topic == open && open != nil }?.id
    }

    private func trail(_ points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for (from, to) in zip(points, points.dropFirst()) {
                let half = (from.y + to.y) / 2
                path.addCurve(to: to, control1: CGPoint(x: from.x, y: half), control2: CGPoint(x: to.x, y: half))
            }
        }
    }

    private func node(_ level: Level, today: TodayStudy?, waits: Bool) -> some View {
        let passed = level.topic.map { store.isPassed(courseKey, $0) } ?? false
        let isToday = today.map { today in
            level.topic.map { topic in
                today.topics.contains { $0.lowercased() == topic.lowercased() }
                    && store.study(courseKey).passed[topic.lowercased()].map { !Swedish.calendar.isDateInToday($0) } != false
            } ?? (today.isRehearsal && !today.done)
        } ?? false
        let name = level.topic ?? String(localized: "Genrep")
        let paused = level.topic.map { state.pausedLevel($0, course: courseKey) != nil } ?? false
        let faded = refreshes && level.topic.map { store.needsRefresh(courseKey, $0) } == true
        return Button { opened = level } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(passed ? Paint.accent.opacity(faded ? 0.35 : 1) : isToday ? Paint.strong : Paint.surface)
                    Circle().strokeBorder(isToday ? Paint.accent : Paint.line, lineWidth: isToday ? 4 : 1)
                    Group {
                        if paused {
                            Image(systemName: "pause.fill")
                        } else if faded {
                            Image(systemName: "arrow.clockwise").foregroundStyle(Paint.ink)
                        } else if passed {
                            Image(systemName: "checkmark")
                        } else if level.topic == nil {
                            Image(systemName: "flag.checkered")
                        } else if isToday {
                            Image(systemName: "star.fill")
                        } else {
                            Text(level.number, format: .number)
                        }
                    }
                    .font(.app(17, .semibold))
                    .foregroundStyle(passed ? Paint.onAccent : isToday ? Paint.onStrong : .ink)
                }
                .frame(width: 58, height: 58)
                Text(verbatim: name).font(.app(11, .medium)).lineLimit(2).multilineTextAlignment(.center)
                    .frame(width: 170)
                if paused {
                    Text("Pausad").font(.app(10, .semibold)).foregroundStyle(Paint.accentInk)
                }
                if !passed, let topic = level.topic?.lowercased() {
                    if let plan = store.study(courseKey).levelPlans[topic] {
                        Text("\(plan.done) av \(plan.steps.count) steg").font(.app(10, .medium)).foregroundStyle(Paint.muted)
                    } else if store.study(courseKey).known.contains(topic) {
                        Text("Kan redan").font(.app(10, .semibold)).foregroundStyle(Paint.accentInk)
                    }
                }
                if passed, let topic = level.topic {
                    StarRow(stars: Stars.of(store.study(courseKey).best[topic.lowercased()]))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            // Snø waits at the first of today's levels.
            if waits { Mascot(pose: .waving, size: 40).offset(x: -18, y: -12) }
        }
        .accessibilityLabel(paused ? Text("\(name), pausad") : faded ? Text("\(name), dags att friska upp") : passed ? Text("\(name), klarad") : isToday ? Text("\(name), i dag") : Text(verbatim: name))
        .popover(isPresented: Binding(get: { opened == level }, set: { if !$0 { opened = nil } }), arrowEdge: .trailing) {
            card(level, passed: passed, today: today)
        }
    }

    private func card(_ level: Level, passed: Bool, today: TodayStudy?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: level.topic ?? String(localized: "Genrep")).font(.app(15, .semibold))
            if let topic = level.topic {
                if refreshes, store.needsRefresh(courseKey, topic) {
                    Text("Det var ett tag sedan. Gör slutprovet igen för att friska upp.").font(.app(12))
                } else if passed {
                    Text("Du har klarat slutprovet.").font(.app(12))
                } else if let mastery = Mastery.of(topic, in: store.study(courseKey).events) {
                    Text("Säkerhet hittills: \(mastery.formatted(.percent.precision(.fractionLength(0))))").font(.app(12))
                } else {
                    Text("Klara slutprovet och få din första stjärna.").font(.app(12))
                }
                let paused = state.pausedLevel(topic, course: courseKey) != nil
                PillButton(title: paused ? "Fortsätt" : passed ? "Repetera" : "Starta", icon: "play.fill", style: .dark) {
                    opened = nil
                    state.beginLevel(topic, course: courseKey)
                }
            } else {
                Text("Gör en gammal tenta på tid och få den rättad.").font(.app(12))
                PillButton(title: "Starta", icon: "play.fill", style: .dark) {
                    opened = nil
                    if let today, today.isRehearsal { state.beginStudy(today) }
                    state.setStudyTool(.grade, for: courseKey)
                }
            }
        }
        .padding(16)
        .frame(width: 260, alignment: .leading)
        .foregroundStyle(Paint.ink)
        .background(Paint.panel)
    }
}

/// Five questions on the level's topic. Four right out of five clears it.
struct LevelTestSheet: View {
    let courseKey: String
    let store: StudyStore
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var state

    private var answers: [String] { store.tests[courseKey]?.answers ?? [] }

    private func answer(_ index: Int) -> Binding<String> {
        Binding(get: { answers.indices.contains(index) ? answers[index] : "" },
                set: {
                    guard answers.indices.contains(index) else { return }
                    store.tests[courseKey]?.answers[index] = $0
                })
    }

    var body: some View {
        let test = store.tests[courseKey]
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Slutprov: \(test?.topic ?? "")").font(.app(18, .semibold)).lineLimit(1)
                Spacer()
                PillButton(title: "Stäng") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let score = test?.score, let test {
                HStack(spacing: 12) {
                    Mascot(pose: test.passed ? .cheering : .determined, size: test.passed ? 84 : 64)
                    VStack(alignment: .leading) {
                        Text(test.passed ? "Nivån är klarad!" : "Inte riktigt än.").font(.app(16, .semibold))
                        if test.passed { StarRow(stars: Stars.of(score), size: 18) }
                        Text("Resultat: \(score.formatted(.percent.precision(.fractionLength(0)))). För att klara nivån krävs 80 %.")
                            .font(.app(12)).foregroundStyle(Paint.muted)
                        if score < 1 {
                            Label("Det du missade ligger nu bland repetitionskorten.", systemImage: "rectangle.on.rectangle")
                                .font(.app(12, .medium))
                        }
                    }
                }
            }
            if store.isBusy(courseKey, "level") {
                ThinkingSnow(text: test?.questions.isEmpty == false ? "Rättar …" : "Snø skriver frågorna …")
            } else if let problem = store.problem(courseKey, "level") {
                Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array((test?.questions ?? []).enumerated()), id: \.offset) { index, question in
                        Inset {
                            Text("Fråga \(index + 1) av \(LevelTest.questionCount)").font(.app(11, .bold))
                            AnswerText(text: question)
                            if let results = test?.results, results.indices.contains(index) {
                                Text(verbatim: answers[index]).font(.app(12)).foregroundStyle(Paint.muted)
                                Text(verbatim: results[index].label).font(.app(12, .bold))
                                if test?.sure[index] == .sure, results[index].score == 0 {
                                    Label("Du var säker men hade fel. Den repeteras först.", systemImage: "exclamationmark.circle")
                                        .font(.app(11, .medium)).foregroundStyle(Paint.warning)
                                }
                                AnswerText(text: results[index].feedback, size: 12)
                            } else if answers.indices.contains(index) {
                                TextField("Ditt svar …", text: answer(index), axis: .vertical)
                                    .snoField().lineLimit(2...5)
                                HStack(spacing: 8) {
                                    Text("Hur säker är du?").font(.app(11)).foregroundStyle(Paint.muted)
                                    ForEach(LevelTest.Confidence.allCases, id: \.self) { how in
                                        PillButton(title: how.title, style: test?.sure[index] == how ? .dark : .light) {
                                            store.tests[courseKey]?.sure[index] = how
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if let test, test.results == nil, !test.questions.isEmpty {
                PillButton(title: "Lämna in", icon: "paperplane", style: .dark) {
                    let answers = answers
                    let exam = state.examDate(for: courseKey, chosen: store.study(courseKey).examDate)
                    Task { await store.gradeTest(courseKey: courseKey, answers: answers, exam: exam, model: model) }
                }
                .disabled(store.isBusy(courseKey, "level"))
            } else if let test, !store.isBusy(courseKey, "level") {
                PillButton(title: "Nytt prov", icon: "arrow.clockwise") {
                    Task { await store.startTest(courseKey: courseKey, topic: test.topic, model: model) }
                }
            }
        }
        .padding(24)
        .frame(width: 620, height: 640)
        .overlay {
            if test?.passed == true { Celebration() }
        }
        .countsAsStudy(courseKey, on: test?.answers)
        .countsAsStudy(courseKey, on: test?.results?.count)
        .foregroundStyle(Paint.ink)
    }

    private var model: ClaudeModel { .forTask(.oral, preferred: preferred) }
}

/// Changing the approach of a course that already has a path.
struct ApproachSheet: View {
    let courseKey: String
    let store: StudyStore
    let exam: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Hur vill du lära dig?").font(.app(18, .semibold))
                Spacer()
                PillButton(title: "Stäng") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("Banan läggs om efter ditt val. Klarade nivåer behålls.").font(.app(12)).foregroundStyle(Paint.muted)
            ScrollView {
                ApproachView(courseKey: courseKey, store: store, exam: exam) { dismiss() }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(width: 560, height: 520)
        .foregroundStyle(Paint.ink)
        .background(Paint.panel)
    }
}
