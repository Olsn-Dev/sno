import SwiftUI

/// Opens a small chat where the student says how the plan feels.
extension AppState {
    /// Every course with the date its plan counts towards.
    func plannedCourses(_ store: StudyStore) -> [PlanTalk.Course] {
        courses.map {
            PlanTalk.Course(key: $0.id, name: $0.name,
                            exam: examDate(for: $0.id, chosen: store.study($0.id).examDate))
        }
    }
}

struct TellSnowButton: View {
    @Environment(StudyStore.self) private var store: StudyStore?
    @State private var shown = false

    var body: some View {
        if let store {
            PillButton(title: "Säg till Snø", icon: "bubble.left") { shown = true }
                .popover(isPresented: $shown, arrowEdge: .bottom) { TellSnowView(store: store).inOwnWindow() }
        }
    }
}

struct TellSnowView: View {
    let store: StudyStore
    @Environment(AppState.self) private var state
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var wish = ""
    @FocusState private var focused: Bool

    private var waiting: Bool { store.busy.contains("*|talk") }

    private func send(_ text: String) {
        guard !waiting else { return }
        let courses = state.plannedCourses(store)
        wish = ""
        Task { await store.tellSnow(text, courses: courses, model: .forTask(.assistant, preferred: preferred)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hur känns plugget?").font(.app(15, .semibold))
            if !store.planTalk.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(store.planTalk) { message in
                            Text(verbatim: message.text)
                                .font(.app(12))
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(Paint.ink.opacity(message.fromStudent ? 0.12 : 0.05),
                                            in: RoundedRectangle(cornerRadius: 12))
                                .frame(maxWidth: .infinity, alignment: message.fromStudent ? .trailing : .leading)
                        }
                    }
                }
                .defaultScrollAnchor(.bottom)
                .frame(height: 220)
            }
            if waiting {
                ThinkingSnow(text: "Snø tänker …", showsMascot: false)
            } else if let problem = store.problem("*", "talk") {
                Label(problem, systemImage: "exclamationmark.triangle").font(.app(11)).foregroundStyle(Paint.warning)
            }
            HStack(spacing: 6) {
                PillButton(title: "För mycket") { send(String(localized: "Det är för mycket plugg per dag.")) }
                PillButton(title: "För lite") { send(String(localized: "Det är för lite plugg per dag.")) }
                PillButton(title: "Ledig i dag") { send(String(localized: "Jag vill vara ledig i dag.")) }
            }
            .disabled(waiting)
            HStack(spacing: 8) {
                TextField("Skriv till Snø …", text: $wish, axis: .vertical)
                    .snoField()
                    .lineLimit(1...3)
                    .focused($focused)
                    .onSubmit { send(wish) }
                PillButton(title: "Skicka", icon: "paperplane", style: .dark) { send(wish) }
                    .disabled(waiting || wish.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            HStack {
                Text("Kursnamn och planens siffror skickas till \(state.aiProvider.name).")
                    .font(.app(10)).foregroundStyle(Paint.muted)
                Spacer()
                if !store.planTalkBefore.isEmpty {
                    PillButton(title: "Ångra", icon: "arrow.uturn.backward") { store.undoPlanTalk() }
                        .disabled(waiting)
                }
            }
        }
        .padding(14)
        .frame(width: 380)
        .foregroundStyle(Paint.ink)
        .onAppear { focused = true }
    }
}
