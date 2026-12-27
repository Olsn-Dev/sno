import SwiftUI

/// Where the student stands before the exam. All of it is counted on the Mac.
struct ExamStatus: Equatable {
    let daysLeft: Int
    /// The level across the topics, weighted by what the old exams give. A topic without enough answers counts as zero.
    let readiness: Double
    let testedTopics: Int
    let topics: Int
    let doneDays: Int
    let missedDays: Int
}

/// What is worth doing next, most pressing first.
enum NextStep: Equatable {
    case analyse(Int)
    case moveMissed(Int)
    case today(TodayStudy)
    case rehearsal(TodayStudy)
    case reviewCards(Int)
    case practise(String)
}

extension StudyStore {
    /// The tools before the exam are shown from when the plan is approved until the exam day is over.
    func isPlanned(_ courseKey: String, exam: Date?, now: Date = .now) -> Bool {
        guard let exam, study(courseKey).planReady else { return false }
        return exam >= Swedish.calendar.startOfDay(for: now)
    }

    func examStatus(_ courseKey: String, exam: Date, now: Date = .now) -> ExamStatus {
        let calendar = Swedish.calendar
        let study = study(courseKey)
        let topics = weightedTopics(for: courseKey)
        let total = topics.reduce(0) { $0 + $1.weight }
        let known = topics.reduce(0) { $0 + $1.weight * ($1.mastery ?? 0) }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: exam)).day ?? 0
        return ExamStatus(daysLeft: max(0, days), readiness: total > 0 ? known / total : 0,
                          testedTopics: topics.count { $0.mastery != nil }, topics: topics.count,
                          doneDays: study.days.count(where: \.done), missedDays: missedDays(courseKey, now: now).count)
    }

    func nextSteps(_ courseKey: String, exam: Date, now: Date = .now) -> [NextStep] {
        var steps: [NextStep] = []
        // Today's pass comes first, so that an exam that keeps failing to be read does not stay on top.
        if let today = today(courseKey, exam: exam, now: now), !today.done {
            steps.append(today.isRehearsal ? .rehearsal(today) : .today(today))
        }
        let waiting = waitingExams(for: courseKey).count
        if waiting > 0 { steps.append(.analyse(waiting)) }
        let missed = missedDays(courseKey, now: now).count
        if missed > 0, moveTarget(courseKey, exam: exam, now: now) != nil { steps.append(.moveMissed(missed)) }
        let due = study(courseKey).dueCards(at: now).count
        if due > 0 { steps.append(.reviewCards(due)) }
        let weakest = weightedTopics(for: courseKey)
            .filter { ($0.mastery ?? 0) < 0.75 }
            .min { ($0.mastery ?? 0, -$0.weight) < ($1.mastery ?? 0, -$1.weight) }
        if let weakest { steps.append(.practise(weakest.name)) }
        return steps
    }
}

/// The first thing seen before the exam: how it looks and what to do now.
struct ExamOverviewView: View {
    let courseKey: String
    let store: StudyStore
    let exam: Date
    @Environment(AppState.self) private var state

    var body: some View {
        let status = store.examStatus(courseKey, exam: exam)
        let steps = store.nextSteps(courseKey, exam: exam)
        let study = store.study(courseKey)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    number("\(status.daysLeft)", "dagar kvar")
                    number(status.readiness.formatted(.percent.precision(.fractionLength(0))), "beredskap")
                    number("\(status.doneDays)", "avbockade dagar")
                    number("\(status.missedDays)", "missade pass")
                }
                Text("Beredskapen räknar ämnen du inte testat som noll. Testade: \(status.testedTopics) av \(status.topics).")
                    .font(.app(11)).foregroundStyle(Paint.muted)
                Inset {
                    Text("Nästa steg").font(.app(14, .semibold))
                    if let first = steps.first {
                        button(first, style: .dark)
                        ForEach(Array(steps.dropFirst().prefix(2).enumerated()), id: \.offset) { button($0.element, style: .light) }
                    } else {
                        Text("Du är ikapp för i dag. Snyggt!").font(.app(12))
                    }
                }
                MissedDays(courseKey: courseKey, store: store, exam: exam)
                FocusTimeLine(course: courseKey)
                topics(study)
                if !study.sessions.isEmpty { reflections(study.sessions) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: courseKey) { store.logPlan(courseKey, exam: exam) }
    }

    private func number(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: value).font(.app(28, .light)).monospacedDigit()
            Text(label).font(.app(11)).foregroundStyle(Paint.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
    }

    private func button(_ step: NextStep, style: PillButton.Style) -> some View {
        let (title, icon): (String, String) = switch step {
        case .analyse(let count): (String(localized: "Analysera tentorna (\(count))"), "sparkles")
        case .moveMissed(let count): (String(localized: "Flytta missade pass (\(count))"), "arrow.turn.down.right")
        case .today(let today): (String(localized: "Börja dagens pass: \(today.topics.joined(separator: " · "))"), "play.fill")
        case .rehearsal: (String(localized: "Genrep: rätta en gammal tenta"), "checkmark.seal")
        case .reviewCards(let count): (String(localized: "Repetera kort (\(count))"), "rectangle.on.rectangle")
        case .practise(let topic): (String(localized: "Testa dig på \(topic) med kort"), "rectangle.on.rectangle")
        }
        return PillButton(title: LocalizedStringKey(title), icon: icon, style: style) { take(step) }
    }

    private func take(_ step: NextStep) {
        switch step {
        case .analyse: open(.exams)
        case .moveMissed: store.moveMissed(courseKey, exam: exam)
        case .today(let today): state.beginStudy(today)
        case .rehearsal(let today):
            state.beginStudy(today)
            open(.grade)
        case .reviewCards: open(.cards)
        case .practise(let topic):
            state.cardTopics[courseKey] = topic
            open(.cards)
        }
    }

    private func open(_ tool: CladeTab) {
        state.setStudyTool(tool, for: courseKey, mode: .exam)
    }

    @ViewBuilder private func topics(_ study: CourseStudy) -> some View {
        let exams = store.analysedExams(for: courseKey)
        let analysed = ExamAnalysis.topics(in: exams)
        // What comes up most often is listed first.
        let ordered = analysed.map(\.name)
            + store.topicNames(for: courseKey).filter { name in !analysed.contains { $0.id == name.lowercased() } }
        if !ordered.isEmpty {
            Inset {
                Text("Hur det går").font(.app(14, .semibold))
                ForEach(ordered, id: \.self) { name in
                    let found = analysed.first { $0.id == name.lowercased() }
                    TopicBars(name: name, onExams: found.map { ($0.examCount, exams.count) },
                              mastery: Mastery.of(name, in: study.events))
                }
            }
        }
    }

    private func reflections(_ sessions: [SessionNote]) -> some View {
        Inset {
            Text("Dina utvärderingar").font(.app(14, .semibold))
            ForEach(sessions.suffix(3).reversed()) { note in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: Swedish.string(note.date, .dateTime.day().month(.abbreviated)))
                        .font(.app(12, .semibold)).frame(width: 60, alignment: .leading)
                    Text(note.feeling.title).font(.app(12, .medium)).frame(width: 50, alignment: .leading)
                    Text(verbatim: note.text.isEmpty ? note.topics.joined(separator: " · ") : note.text)
                        .font(.app(12)).foregroundStyle(Paint.muted)
                }
            }
        }
    }
}

/// Planning comes first. The tools appear once the student has said the plan is good.
struct ExamSetupView: View {
    let courseKey: String
    let store: StudyStore
    /// Nil until there is a plan to approve.
    let canFinish: Bool
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @Environment(AppState.self) private var state

    var body: some View {
        let analysed = store.analysedExams(for: courseKey).count
        let waiting = store.waitingExams(for: courseKey).count
        let analysis = store.analysis[courseKey]
        VStack(alignment: .leading, spacing: 10) {
            Text("Börja med att planera").font(.app(18, .semibold))
            step(1, done: analysed > 0 && waiting == 0, "Lägg till gamla tentor till vänster och analysera dem.")
            if let progress = analysis?.progress {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(verbatim: progress).font(.app(12))
                }
            } else if waiting > 0 {
                HStack(spacing: 10) {
                    PillButton(title: "Analysera", icon: "sparkles", style: .dark) {
                        let model = ClaudeModel.forTask(.examAnalysis, preferred: preferred)
                        Task { await store.analyse(courseKey: courseKey, model: model) }
                    }
                    Text("Tentor som skickas till \(AIProvider.current.name): \(waiting), en fråga per tenta.").font(.app(11)).foregroundStyle(Paint.muted)
                }
            }
            ForEach(analysis?.problems ?? [], id: \.self) { Text(verbatim: $0).font(.app(11)).foregroundStyle(Paint.warning) }
            step(2, done: canFinish, "Välj tentadatum och hur mycket du vill plugga per dag.")
            step(3, done: false, "Se över dagarna och tryck på ”Klar”.")
            PillButton(title: "Klar, använd planen", icon: "checkmark", style: .dark) {
                store.saveLevels(courseKey, exam: state.examDate(for: courseKey, chosen: store.study(courseKey).examDate))
                state.setStudyTool(.path, for: courseKey, mode: .exam)
                store.update(courseKey) { $0.planReady = true }
            }
            .disabled(!canFinish)
            PlanView(courseKey: courseKey, store: store)
        }
        // A plan for an exam that has been is over, so a new date has to be approved again.
        .onAppear {
            if store.study(courseKey).planReady { store.update(courseKey) { $0.planReady = false } }
        }
    }

    private func step(_ number: Int, done: Bool, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
                .foregroundStyle(done ? Paint.accent : Paint.muted)
            Text(text).font(.app(12))
        }
    }
}
