import SwiftUI

enum CladeTab: String, CaseIterable {
    case path, status, chat, exams, grade, practice, oral, cards, map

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
        }
    }
}

/// The study page's two halves, each with its own tools.
enum StudyMode: CaseIterable {
    case course, exam

    var title: LocalizedStringKey {
        switch self {
        case .course: "I kursen"
        case .exam: "Inför tentan"
        }
    }

    var tools: [CladeTab] {
        switch self {
        case .course: [.chat, .practice, .cards, .oral, .map]
        case .exam: [.path, .status, .chat, .practice, .cards, .oral, .map, .exams, .grade]
        }
    }
}

/// Everything Snø does for one course. Opening a tab never calls Claude.
struct StudyTools: View {
    let courseKey: String
    let store: StudyStore
    let mode: StudyMode
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @Environment(AppState.self) private var state
    @State private var editing = false

    var body: some View {
        if mode == .exam {
            let study = store.study(courseKey)
            let exam = state.examDate(for: courseKey, chosen: study.examDate)
            let planned = !store.plan(for: courseKey, exam: exam).isEmpty
            if let exam, store.isPlanned(courseKey, exam: exam) {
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
                    tools(exam: exam)
                }
            } else {
                ExamSetupView(courseKey: courseKey, store: store, canFinish: planned)
            }
        } else {
            tools(exam: nil)
        }
    }

    private func tools(exam: Date?) -> some View {
        let tab = state.studyTool(for: courseKey, mode: mode)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                CapsulePicker(options: mode.tools, selection: Binding(get: { tab }, set: { state.setStudyTool($0, for: courseKey, mode: mode) })) {
                    Text($0.title)
                }
                Spacer()
                if mode == .exam {
                    CircleButton(icon: "calendar", label: "Ändra planen", size: 32) { editing = true }
                } else {
                    Text(AIProvider.current == .claude ? ClaudeModel.forTask(.chat, preferred: preferred).name : "Gemini").font(.app(11)).foregroundStyle(Paint.muted)
                }
            }
            Group {
                switch tab {
                case .path:
                    if let exam { LevelMapView(courseKey: courseKey, store: store, exam: exam) }
                case .status:
                    if let exam { ExamOverviewView(courseKey: courseKey, store: store, exam: exam) }
                case .chat: ChatView(courseKey: courseKey, store: store)
                case .exams: ExamAnalysisView(courseKey: courseKey, store: store)
                case .grade: GradeView(courseKey: courseKey, store: store)
                case .practice: PracticeView(courseKey: courseKey, store: store)
                case .oral: OralView(courseKey: courseKey, store: store)
                case .cards: CardsView(courseKey: courseKey, store: store, startTopic: state.cardTopics[courseKey] ?? "")
                case .map: ConceptMapView(courseKey: courseKey, store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// Text from Claude, with its formulas drawn.
struct AnswerText: View {
    let text: String
    var size: CGFloat = 13

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(AnswerPart.split(text).enumerated()), id: \.offset) { _, part in
                switch part {
                case .text(let text): Text(verbatim: text).font(.app(size)).textSelection(.enabled)
                case .formula(let source): FormulaView(source: source)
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
