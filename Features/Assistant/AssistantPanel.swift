import SwiftUI

/// The general Snø, opened from any page.
struct AssistantPanel: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var study: StudyStore?
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var question = ""
    /// A question held until the student has said whether the calendar may be sent.
    @State private var held: String?
    @FocusState private var focused: Bool

    private var waiting: Bool { state.assistant.contains { $0.text == nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Fråga Snø").font(.app(20, .medium))
                Spacer()
                if !state.assistant.isEmpty { PillButton(title: "Rensa") { state.assistant = [] } }
                PillButton(title: "Stäng") { state.overlay = nil }
            }
            Label(state.hasOwnData || state.mailConnected ? "Det du har kopplat är ditt. Uppgifter är fortfarande demodata."
                  : "Bygger på demodata tills du har kopplat kalendern eller Mail.", systemImage: "info.circle")
                .font(.app(11)).foregroundStyle(Paint.warning)
            HStack(spacing: 6) {
                ForEach(Overview.Question.allCases, id: \.self) { question in
                    Button { state.answer(question, study: study) } label: {
                        Text(verbatim: question.title).font(.app(12, .medium))
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(Paint.inset, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if state.assistant.isEmpty {
                        MascotEmpty(pose: .calm, text: "Fråga om det som är på gång. Knapparna drar inget av din gräns.", size: 100)
                    }
                    ForEach(state.assistant) { turn in exchange(turn) }
                }
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            if let held, needsMailAnswer(held) {
                Inset {
                    Text("Får mejlens ämnesrader och avsändare skickas till Claude när du frågar om mejl?").font(.app(13, .medium))
                    Text("Aldrig själva texten. Du kan ändra dig i Inställningar.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    HStack {
                        PillButton(title: "Ja, skicka med dem", style: .dark) { decideMail(true) }
                        PillButton(title: "Nej, utan mejlen") { decideMail(false) }
                    }
                }
            } else if held != nil {
                Inset {
                    Text("Får dina händelser och inlämningar skickas till Claude när du ställer frågor?").font(.app(13, .medium))
                    Text("Titel, plats eller kurs och tid, inte betyg eller anslag. Du kan ändra dig i Inställningar.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    HStack {
                        PillButton(title: "Ja, skicka med dem", style: .dark) { decide(true) }
                        PillButton(title: "Nej, utan dem") { decide(false) }
                    }
                }
            }
            HStack(spacing: 10) {
                TextField("Skriv en fråga …", text: $question, axis: .vertical)
                    .snoField()
                    .lineLimit(1...3)
                    .focused($focused)
                    .onSubmit(send)
                PillButton(title: "Skicka", icon: "paperplane", style: .dark, action: send)
                    .disabled(waiting)
            }
            Text("Skrivna frågor skickas till Claude med dina uppgifter, deadlines och händelser. Mejlrubriker och avsändare bara om du frågar om mejl.")
                .font(.app(10)).foregroundStyle(Paint.muted)
        }
        .onAppear { focused = true }
    }

    @ViewBuilder private func exchange(_ turn: AssistantTurn) -> some View {
        Text(verbatim: turn.question)
            .font(.app(13, .medium))
            .padding(10)
            .foregroundStyle(Paint.onStrong)
            .background(Paint.strong, in: RoundedRectangle(cornerRadius: 14))
            .frame(maxWidth: .infinity, alignment: .trailing)
        Inset {
            if let text = turn.text {
                if !text.isEmpty { AnswerText(text: text) }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Snø arbetar …").font(.app(12))
                }
            }
            ForEach(turn.items) { item in row(item) }
            if turn.outsideData {
                Text("Inte från dina uppgifter.").font(.app(11)).foregroundStyle(Paint.warning)
            }
            if turn.text != nil {
                Text(turn.fromClaude ? "Svar från Claude" : "Direkt ur Snø, utan AI")
                    .font(.app(10)).foregroundStyle(Paint.muted)
            }
        }
    }

    private func row(_ item: OverviewItem) -> some View {
        Button { open(item) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: icon(item.kind)).frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: item.title).font(.app(13, .medium))
                    let when = item.date.map { Overview.when($0, now: .now, allDay: item.allDay) }
                    Text(verbatim: [item.detail, when].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.app(11)).foregroundStyle(item.overdue ? Paint.warning : Paint.muted)
                }
                Spacer()
            }
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func icon(_ kind: OverviewItem.Kind) -> String {
        switch kind {
        case .task: "checklist"
        case .assignment: "flag"
        case .event: "calendar"
        case .exam: "graduationcap"
        case .mail: "envelope"
        case .study: "rectangle.on.rectangle"
        }
    }

    private func open(_ item: OverviewItem) {
        switch item.kind {
        case .task: state.page = .tasks
        case .event: state.page = .calendar
        case .mail: state.page = .inbox
        case .assignment, .exam, .study:
            state.selectedCourse = state.courses.first { $0.name == item.detail }?.id
            state.page = .courses
        }
        state.overlay = nil
    }

    private func send() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !waiting else { return }
        question = ""
        proceed(text)
    }

    private func needsMailAnswer(_ text: String) -> Bool {
        state.mailConnected && state.mailToClaude == nil && Assistant.asksAboutMail(text)
    }

    /// Sends the question, or holds it until the student has answered what may be sent with it.
    private func proceed(_ text: String) {
        if needsMailAnswer(text) || state.hasOwnData && state.calendarToClaude == nil {
            held = text
        } else {
            held = nil
            submit(text)
        }
    }

    private func decide(_ share: Bool) {
        state.calendarToClaude = share
        if let held { proceed(held) }
    }

    private func decideMail(_ share: Bool) {
        state.mailToClaude = share
        if let held { proceed(held) }
    }

    private func submit(_ text: String) {
        let model = ClaudeModel.forTask(.assistant, preferred: preferred)
        // Without the study store Claude is still asked, just not through its replaceable entry point.
        var ask: Ask = { blocks, system, model in
            try await ClaudeCLI.locate().converse(blocks, system: system, model: model)
        }
        if let study { ask = study.ask }
        let send = ask
        Task { await state.ask(text, study: study, model: model, ask: send) }
    }
}
