import SwiftUI

enum CladeTab: String, CaseIterable {
    case chat, exams, grade, practice, oral, cards, plan, map

    var title: LocalizedStringKey {
        switch self {
        case .chat: "Chatt"
        case .exams: "Tentor"
        case .grade: "Rätta"
        case .practice: "Öva"
        case .oral: "Muntligt"
        case .cards: "Kort"
        case .plan: "Plan"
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
        case .exam: [.plan, .exams, .grade]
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

    var body: some View {
        let tab = state.studyTool(for: courseKey, mode: mode)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CapsulePicker(options: mode.tools, selection: Binding(get: { tab }, set: { state.setStudyTool($0, for: courseKey, mode: mode) })) {
                    Text($0.title)
                }
                Spacer()
                Text(ClaudeModel.forTask(.chat, preferred: preferred).name).font(.app(11)).foregroundStyle(Paint.muted)
            }
            Group {
                switch tab {
                case .chat: ChatView(courseKey: courseKey, store: store)
                case .exams: ExamAnalysisView(courseKey: courseKey, store: store)
                case .grade: GradeView(courseKey: courseKey, store: store)
                case .practice: PracticeView(courseKey: courseKey, store: store)
                case .oral: OralView(courseKey: courseKey, store: store)
                case .cards: CardsView(courseKey: courseKey, store: store)
                case .plan: PlanView(courseKey: courseKey, store: store)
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
