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

/// Everything Clåde does for one course. Opening a tab never calls Claude.
struct CladeSheet: View {
    let courseKey: String
    let courseName: String
    let store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var tab = CladeTab.chat

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Clåde · \(courseName)").font(.app(18, .medium)).lineLimit(1)
                Spacer()
                Text(ClaudeModel.forTask(.chat, preferred: preferred).name).font(.app(11)).foregroundStyle(Paint.muted)
                PillButton(title: "Stäng") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            CapsulePicker(options: CladeTab.allCases, selection: $tab) { Text($0.title) }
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
        .padding(20)
        .frame(width: 800, height: 660)
        .foregroundStyle(Paint.ink)
        .background(Paint.panel)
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
                Text("Clåde arbetar …").font(.app(12))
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
