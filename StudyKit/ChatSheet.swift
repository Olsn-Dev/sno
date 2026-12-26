import SwiftUI

struct ChatTurn: Identifiable, Sendable {
    let id = UUID()
    let question: String
    var answer: TutorAnswer?
    var error: String?
    var sentPages = 0
    var totalPages = 0
    var sentImages = 0
}

extension StudyStore {
    /// Sends the question with the relevant pages. The chat is kept until Snø quits.
    func ask(_ question: String, courseKey: String, model: ClaudeModel) async {
        let history = (chats[courseKey] ?? []).compactMap { turn in
            turn.answer.map { (question: turn.question, answer: $0.text) }
        }
        var turn = ChatTurn(question: question)
        let id = turn.id
        chats[courseKey, default: []].append(turn)

        let documents = documents(for: courseKey)
        let ids = documents.map(\.id)
        let all = documents.flatMap { document in
            pages(of: document.id).enumerated().map {
                MaterialPage(documentID: document.id, title: document.title, number: $0.offset + 1, text: $0.element,
                             isNotes: document.kind == .notes)
            }
        }
        // A follow-up often only makes sense together with the question before it.
        let selection = Tutor.selection(from: all, for: (history.suffix(2).map(\.question) + [question]).joined(separator: " "))
        let images = selection.images.map { (file: file(for: $0.documentID), page: $0) }
        let prompt = Tutor.prompt(question: question, history: history, pages: selection.text, documents: ids,
                                  totalPages: all.count)

        do {
            let blocks = await Task.detached {
                var blocks: [ClaudeCLI.Block] = [.text(prompt)]
                for image in images {
                    guard let data = PageImage.jpeg(of: image.file, page: image.page.number) else { continue }
                    let number = (ids.firstIndex(of: image.page.documentID) ?? 0) + 1
                    blocks.append(.text("Image of doc \(number), page \(image.page.number):"))
                    blocks.append(.jpeg(data))
                }
                return blocks
            }.value
            let reply = try await ClaudeCLI.locate().converse(blocks, system: Tutor.system, model: model)
            turn.answer = Tutor.answer(from: reply, pages: selection.text, documents: ids)
            turn.sentPages = selection.text.count
            turn.totalPages = all.count
            turn.sentImages = images.count
        } catch {
            turn.error = Self.describe(error)
        }
        if let index = chats[courseKey]?.firstIndex(where: { $0.id == id }) {
            chats[courseKey]?[index] = turn
        }
    }

    static func describe(_ error: Error) -> String {
        switch error as? ClaudeCLI.Failure {
        case .notInstalled: String(localized: "Claude Code hittades inte.")
        case .notLoggedIn: String(localized: "Claude Code är inte inloggad. Kör claude auth login i Terminal.")
        case .notSubscription(let method): String(localized: "Avbröt: inloggningen är inte ett Claude-abonnemang (\(method)).")
        case .unsafeSession: String(localized: "Avbröt: Claude fick verktyg som den inte ska ha.")
        case .noAnswer, nil: String(localized: "Inget svar från Claude. Gränsen kan vara nådd, se Inställningar.")
        }
    }
}

struct ChatSheet: View {
    let courseKey: String
    let courseName: String
    let store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var question = ""
    @State private var source: Citation?
    @FocusState private var focused: Bool

    private var turns: [ChatTurn] { store.chats[courseKey] ?? [] }
    private var waiting: Bool { turns.last.map { $0.answer == nil && $0.error == nil } ?? false }
    private var model: ClaudeModel { .forTask(.chat, preferred: preferred) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Fråga Clåde · \(courseName)").font(.app(18, .medium)).lineLimit(1)
                Spacer()
                Text(model.name).font(.app(11)).foregroundStyle(Paint.muted)
                PillButton(title: "Stäng") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if turns.isEmpty {
                        MascotEmpty(pose: .reading, text: "Fråga något om kursmaterialet.", size: 110)
                    }
                    ForEach(turns) { turn in exchange(turn) }
                }
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            HStack(spacing: 10) {
                TextField("Skriv en fråga …", text: $question, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .focused($focused)
                    .onSubmit(send)
                PillButton(title: "Skicka", icon: "paperplane", style: .dark, action: send)
                    .disabled(waiting)
            }
            Text("Relevanta sidor ur ditt material skickas till Claude. Kontrollera alltid viktiga svar mot källan.")
                .font(.app(11)).foregroundStyle(Paint.muted)
        }
        .padding(20)
        .frame(width: 720, height: 620)
        .foregroundStyle(Paint.ink)
        .background(Paint.panel)
        .onAppear { focused = true }
        .sheet(item: $source) { SourceSheet(citation: $0, file: store.file(for: $0.documentID)) }
    }

    @ViewBuilder private func exchange(_ turn: ChatTurn) -> some View {
        Text(verbatim: turn.question)
            .font(.app(13, .medium))
            .padding(12)
            .foregroundStyle(Paint.onStrong)
            .background(Paint.strong, in: RoundedRectangle(cornerRadius: 16))
            .frame(maxWidth: .infinity, alignment: .trailing)
        HStack(alignment: .top, spacing: 10) {
            Mascot(pose: pose(turn), size: 44)
            VStack(alignment: .leading, spacing: 8) {
                if let answer = turn.answer {
                    reply(answer, turn)
                    Text("Skickade sidor: \(turn.sentPages), varav \(turn.sentImages) som bild")
                        .font(.app(10)).foregroundStyle(Paint.muted)
                } else if let error = turn.error {
                    Text(verbatim: error).font(.app(13)).foregroundStyle(Paint.warning)
                } else {
                    Text("Läser materialet …").font(.app(13)).foregroundStyle(Paint.muted)
                }
            }
            .padding(12)
            .background(Paint.inset, in: RoundedRectangle(cornerRadius: 16))
            Spacer(minLength: 40)
        }
    }

    @ViewBuilder private func reply(_ answer: TutorAnswer, _ turn: ChatTurn) -> some View {
        if !answer.found {
            Group {
                if turn.sentPages < turn.totalPages {
                    Label("Hittades inte på de \(turn.sentPages) av \(turn.totalPages) sidor som skickades.",
                          systemImage: "questionmark.circle")
                } else {
                    Label("Svaret finns inte i ditt material.", systemImage: "questionmark.circle")
                }
            }
            .font(.app(13, .bold))
        }
        ForEach(Array(AnswerPart.split(answer.text).enumerated()), id: \.offset) { _, part in
            switch part {
            case .text(let text): Text(verbatim: text).font(.app(13)).textSelection(.enabled)
            case .formula(let source): FormulaView(source: source)
            }
        }
        ForEach(answer.citations) { citation in
            Button { source = citation } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "quote.opening")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "”\(citation.quote)”").lineLimit(2)
                        Text("\(citation.title), sida \(citation.page)").foregroundStyle(Paint.muted)
                    }
                }
                .font(.app(11))
                .multilineTextAlignment(.leading)
                .padding(9)
                .background(Paint.surface, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        if answer.found, answer.citations.isEmpty {
            Label("Ingen källa kunde bekräftas. Lita inte på svaret utan att kontrollera det.",
                  systemImage: "exclamationmark.triangle")
                .font(.app(11, .medium)).foregroundStyle(Paint.warning)
        } else if answer.rejected > 0 {
            Text("Citat som inte hittades på sidan och därför tagits bort: \(answer.rejected)")
                .font(.app(11)).foregroundStyle(Paint.warning)
        }
    }

    private func pose(_ turn: ChatTurn) -> MascotPose {
        if turn.error != nil { return .worried }
        guard let answer = turn.answer else { return .thinking }
        return answer.found ? .calm : .worried
    }

    private func send() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !waiting else { return }
        question = ""
        Task { await store.ask(text, courseKey: courseKey, model: model) }
    }
}

/// The cited page, with the passage marked.
struct SourceSheet: View {
    let citation: Citation
    let file: URL
    @Environment(\.dismiss) private var dismiss
    @State private var image: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(citation.title), sida \(citation.page)").font(.app(16, .medium)).lineLimit(1)
                Spacer()
                PillButton(title: "Stäng", style: .dark) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            Text(verbatim: "”\(citation.quote)”")
                .font(.app(12, .medium))
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Paint.inset, in: RoundedRectangle(cornerRadius: 12))
            ScrollView {
                if let image {
                    Image(nsImage: image).resizable().scaledToFit()
                        .accessibilityLabel(Text("\(citation.title), sida \(citation.page)"))
                } else {
                    MascotEmpty(pose: .worried, text: "Sidan kunde inte visas.")
                }
            }
        }
        .padding(18)
        .frame(width: 640, height: 720)
        .foregroundStyle(Paint.ink)
        .background(Paint.panel)
        .onAppear { image = PageImage.highlighted(of: file, page: citation.page, quote: citation.quote) }
    }
}
