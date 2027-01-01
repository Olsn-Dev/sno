import SwiftUI

enum CladeTab: String, CaseIterable {
    case path, chat, practice, cards, oral, grade, status, exams, map, about

    /// The three things a course is used for. The rest is under "Mer".
    static let main: [CladeTab] = [.path, .chat, .practice]
    static let training: [CladeTab] = [.practice, .cards, .oral, .grade]
    static let more: [CladeTab] = [.status, .exams, .map, .about]

    var title: LocalizedStringKey {
        switch self {
        case .path: "Bana"
        case .status: "Översikt"
        case .chat: "Chatt"
        case .exams: "Tentor"
        case .grade: "Rätta"
        case .practice: "Öva"
        case .oral: "Muntligt"
        case .cards: "Kort"
        case .map: "Karta"
        case .about: "Om kursen"
        }
    }
}

/// Everything Snø does for one course. Opening a tab never calls Claude.
struct StudyTools: View {
    let courseKey: String
    let store: StudyStore
    @Environment(AppState.self) private var state
    @State private var editing = false

    /// The exam date once the plan for it is approved.
    private var exam: Date? {
        let exam = state.examDate(for: courseKey, chosen: store.study(courseKey).examDate)
        return store.isPlanned(courseKey, exam: exam) ? exam : nil
    }

    /// Without a plan the only thing to suggest is what is due, since the path itself leads to a plan.
    private var next: NextStep? {
        if let exam { return store.nextSteps(courseKey, exam: exam).first }
        let due = store.study(courseKey).dueCards().count
        return due > 0 ? .reviewCards(due) : nil
    }

    var body: some View {
        let tab = state.studyTool(for: courseKey)
        let group = CladeTab.training.contains(tab) ? .practice : tab
        VStack(alignment: .leading, spacing: 12) {
            // The next level and what else is waiting, unless a sitting is already under way.
            if state.studySession?.courseKey != courseKey {
                let level = exam.flatMap { store.nextLevel(courseKey, exam: $0) }
                HStack(spacing: 10) {
                    if let level {
                        PillButton(title: "Nästa nivå: \(level)", icon: "play.fill", style: .dark) {
                            state.beginGuidedLevel(level, course: courseKey, store: store)
                        }
                        .help("Öppnar nivån i guidat läge")
                    }
                    if let next, level == nil || !next.isTodaysLevels {
                        if level == nil { Text("Nästa steg").font(.app(12, .semibold)).foregroundStyle(Paint.muted) }
                        NextStepButton(courseKey: courseKey, store: store, step: next, style: level == nil ? .dark : .light)
                    }
                }
            }
            HStack(spacing: 10) {
                CapsulePicker(options: CladeTab.main, selection: Binding(get: { group }, set: { show($0) })) {
                    Text($0 == .practice ? "Träna" : $0.title)
                }
                Spacer()
                PillMenu(selected: CladeTab.more.contains(tab)) {
                    ForEach(CladeTab.more, id: \.self) { item in
                        if item != .status || exam != nil {
                            Button { show(item) } label: { Text(item.title) }
                        }
                    }
                    if exam != nil {
                        Divider()
                        Button("Ändra planen") {
                            show(.path)
                            editing = true
                        }
                    }
                    Divider()
                    Button("Ta bort kursen …", role: .destructive) {
                        state.courseToDelete = state.courses.first { $0.id == courseKey }
                    }
                } label: {
                    Text(CladeTab.more.contains(tab) ? tab.title : "Mer")
                }
            }
            if group == .practice {
                HStack(spacing: 8) {
                    ForEach(CladeTab.training, id: \.self) { item in
                        PillButton(title: item == .practice ? "Övningstenta" : item.title,
                                   style: item == tab ? .dark : .light) { show(item) }
                    }
                }
            }
            Group {
                switch tab {
                case .path: path
                case .status:
                    if let exam {
                        ExamOverviewView(courseKey: courseKey, store: store, exam: exam)
                    } else {
                        path
                    }
                case .chat: ChatView(courseKey: courseKey, store: store)
                case .exams: ExamAnalysisView(courseKey: courseKey, store: store)
                case .grade: GradeView(courseKey: courseKey, store: store)
                case .practice: PracticeView(courseKey: courseKey, store: store)
                case .oral: OralView(courseKey: courseKey, store: store)
                case .cards: CardsView(courseKey: courseKey, store: store, startTopic: state.cardTopics[courseKey] ?? "")
                case .map: ConceptMapView(courseKey: courseKey, store: store)
                case .about:
                    if let course = state.courses.first(where: { $0.id == courseKey }) { CourseAbout(course: course) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// The map of levels once there is a plan, and until then the way to make one.
    @ViewBuilder private var path: some View {
        if let exam {
            if editing {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Ändra planen").font(.app(18, .semibold))
                        Spacer()
                        PillButton(title: "Klar", icon: "checkmark", style: .dark) { editing = false }
                    }
                    PlanView(courseKey: courseKey, store: store)
                }
            } else {
                LevelMapView(courseKey: courseKey, store: store, exam: exam)
            }
        } else {
            CourseSetupView(courseKey: courseKey, store: store)
        }
    }

    private func show(_ tool: CladeTab) {
        editing = false
        state.setStudyTool(tool, for: courseKey)
    }
}

/// Text from Claude, with its formulas and figures drawn.
struct AnswerText: View {
    let text: String
    var size: CGFloat = 13

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(AnswerPart.split(text).enumerated()), id: \.offset) { _, part in
                switch part {
                case .text(let text): Text(verbatim: text).font(.app(size)).textSelection(.enabled)
                case .formula(let source): FormulaView(source: source)
                case .figure(let figure): FigureCard(figure: figure)
                case .brokenFigure:
                    Label("Figuren gick inte att rita. Be om den igen.", systemImage: "pencil.slash")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
            }
        }
    }
}

/// Shows that a request is running, or why the last one failed.
struct RequestStatus: View {
    let store: StudyStore
    let courseKey: String
    let feature: String

    var body: some View {
        if store.isBusy(courseKey, feature) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Snø arbetar …").font(.app(12))
            }
        } else if let problem = store.problem(courseKey, feature) {
            Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
        }
    }
}

/// A block on the panel.
struct Inset<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
    }
}
