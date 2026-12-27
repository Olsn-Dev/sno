import SwiftUI

/// Which AI answers, its model, how much of the limit is used and a connection test.
struct CladeSettingsCard: View {
    private enum Status {
        case idle, running
        case answered(String)
        case failed(String)
    }

    @Environment(AppState.self) private var state
    @AppStorage("cladeModel") private var model = ClaudeModel.sonnet
    @AppStorage(SnowVoice.key) private var voice = SnowVoice.standard
    @AppStorage(SnowAttitude.key) private var attitude = SnowAttitude.standard
    @AppStorage(AntigravityCLI.modelKey) private var geminiModel = AntigravityCLI.defaultModel
    @AppStorage("webSearch") private var webSearch = true
    @State private var geminiModels: [AntigravityCLI.Model] = []
    @State private var status = Status.idle
    @State private var usage: ClaudeUsage?
    @State private var loadingUsage = false
    @State private var confirmOpus = false

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 24) {
                Mascot(pose: pose, size: 72)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Snø").font(.app(20, .medium))
                    CapsulePicker(options: AIProvider.allCases, selection: Binding(
                        get: { state.aiProvider }, set: { state.aiProvider = $0 })) { Text(verbatim: $0.title) }
                    if state.aiProvider == .claude { claudeModels } else { antigravityModels }
                    HStack(spacing: 8) {
                        PillPicker(title: "Röst", selection: $voice, options: SnowVoice.allCases, name: { $0.name })
                        PillPicker(title: "Personlighet", selection: $attitude, options: SnowAttitude.allCases,
                                   name: { $0.name })
                    }
                    Text("Gäller chatten. Rättningen är lika noggrann, hur Snø än pratar.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    Toggle("Sök på webben när svaret inte finns i materialet", isOn: $webSearch).font(.app(12))
                    Text("Bara frågan och kursens namn skickas till sökningen, inget ur materialet.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    PillButton(title: "Testa anslutningen", icon: "bolt") { Task { await test() } }
                    message.font(.app(12)).foregroundStyle(Paint.muted).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Användning").font(.app(15, .medium))
                        Spacer()
                        CircleButton(icon: "arrow.clockwise", label: "Uppdatera", size: 30) {
                            Task { await loadUsage() }
                        }
                    }
                    if state.aiProvider == .claude { meter("5-timmarsfönstret", usage?.session) }
                    meter("Veckan", usage?.week)
                    Text(loadingUsage ? "Hämtar …" : state.aiProvider == .claude
                         ? "Gäller hela ditt abonnemang, även Claude Code."
                         : "Gäller Gemini-modellerna i ditt Antigravity-konto.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
                .frame(width: 360)
            }
        }
        // Also runs again when the other AI is picked.
        .task(id: state.aiProvider) {
            status = .idle
            usage = nil
            loadingUsage = false
            if state.aiProvider == .antigravity, geminiModels.isEmpty {
                geminiModels = (try? await AntigravityCLI.locate().models()) ?? []
            }
            await loadUsage()
        }
        .confirmationDialog("Byta till Opus?", isPresented: $confirmOpus) {
            Button("Använd Opus") { model = .opus }
            Button("Behåll Sonnet", role: .cancel) { model = .sonnet }
        } message: {
            Text("Opus drar betydligt mer av din användningsgräns än Sonnet. Sonnet räcker för de flesta svar och lösningar.")
        }
    }

    @ViewBuilder private var claudeModels: some View {
        CapsulePicker(options: ClaudeModel.choices, selection: selection) { Text($0.name) }
        Text("Anslutningstestet körs med Haiku 5.5 för att spara på gränsen.")
            .font(.app(11)).foregroundStyle(Paint.muted)
        if model == .opus {
            Label("Opus drar betydligt mer av din användningsgräns.", systemImage: "exclamationmark.triangle")
                .font(.app(12, .medium)).foregroundStyle(Paint.warning)
        }
    }

    @ViewBuilder private var antigravityModels: some View {
        // A saved choice that is no longer offered is still shown.
        let saved = geminiModel.isEmpty || geminiModels.contains { $0.id == geminiModel } ? [] : [geminiModel]
        PillPicker(title: "Modell", selection: $geminiModel, options: [""] + geminiModels.map { $0.id } + saved, name: { id in
            id.isEmpty ? String(localized: "Antigravitys standard") : geminiModels.first { $0.id == id }?.name ?? id
        })
        Label("Det du frågar Snø skickas till Google, även bilder på sidor och lösningar.",
              systemImage: "info.circle")
            .font(.app(11)).foregroundStyle(Paint.warning)
    }

    /// Choosing Opus goes through the warning first.
    private var selection: Binding<ClaudeModel> {
        Binding(get: { model }, set: { choice in
            if choice == .opus, model != .opus { confirmOpus = true } else { model = choice }
        })
    }

    private func meter(_ title: LocalizedStringKey, _ limit: ClaudeUsage.Limit?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.app(12, .medium))
                Spacer()
                if let limit {
                    Text(Double(limit.percent) / 100, format: .percent).font(.app(12, .bold))
                } else {
                    Text(verbatim: "–").font(.app(12))
                }
            }
            ProgressView(value: Double(min(limit?.percent ?? 0, 100)), total: 100)
                .tint(Paint.accentInk)
            if let resets = limit?.resets {
                Text("Nollställs \(Swedish.string(resets, .dateTime.day().month(.abbreviated).hour().minute()))")
                    .font(.app(11)).foregroundStyle(Paint.muted)
            }
        }
    }

    private var pose: MascotPose {
        switch status {
        case .idle: .reading
        case .running: .thinking
        case .answered: .cheering
        case .failed: .worried
        }
    }

    private var message: Text {
        switch status {
        case .idle: Text("Testet skickar en kort fråga. Inga kursfiler skickas.")
        case .running: Text("Frågar \(state.aiProvider.name) …")
        case .answered(let answer): Text(verbatim: answer)
        case .failed(let problem): Text(verbatim: problem)
        }
    }

    private func test() async {
        if case .running = status { return }
        status = .running
        let provider = state.aiProvider
        let question = "Säg hej till en student i en mening."
        do {
            let answer = switch provider {
            case .claude:
                try await ClaudeCLI.locate().ask(question, model: .forTask(.connectionTest, preferred: model))
            case .antigravity:
                try await AntigravityCLI.locate().converse([.text(question)], system: "You are Snø, a study tutor. Answer briefly.",
                                                           model: geminiModel)
            }
            // The other AI may have been picked while waiting.
            if state.aiProvider == provider { status = .answered(answer) }
        } catch {
            if state.aiProvider == provider { status = .failed(StudyStore.describe(error)) }
        }
        await loadUsage()
    }

    private func loadUsage() async {
        if loadingUsage { return }
        loadingUsage = true
        let provider = state.aiProvider
        let read = switch provider {
        case .claude: try? await ClaudeCLI.locate().usage()
        case .antigravity: try? await AntigravityCLI.locate().usage()
        }
        guard state.aiProvider == provider else { return }
        usage = read
        loadingUsage = false
    }
}
