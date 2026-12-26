import SwiftUI

/// Model choice, subscription usage and a connection test for Clåde.
struct CladeSettingsCard: View {
    private enum Status {
        case idle, running
        case answered(String)
        case failed(ClaudeCLI.Failure?)
    }

    @AppStorage("cladeModel") private var model = ClaudeModel.sonnet
    @State private var status = Status.idle
    @State private var usage: ClaudeUsage?
    @State private var loadingUsage = false
    @State private var confirmOpus = false

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 24) {
                Mascot(pose: pose, size: 72)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Clåde").font(.app(20, .medium))
                    CapsulePicker(options: ClaudeModel.choices, selection: selection) { Text($0.name) }
                    Text("De enklaste sakerna körs automatiskt med Haiku 5.5 för att spara på gränsen.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    if model == .opus {
                        Label("Opus drar betydligt mer av din användningsgräns.", systemImage: "exclamationmark.triangle")
                            .font(.app(12, .medium)).foregroundStyle(Paint.warning)
                    }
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
                    meter("5-timmarsfönstret", usage?.session)
                    meter("Veckan", usage?.week)
                    Text(loadingUsage ? "Hämtar …" : "Gäller hela ditt abonnemang, även Claude Code.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
                .frame(width: 360)
            }
        }
        .task { await loadUsage() }
        .confirmationDialog("Byta till Opus?", isPresented: $confirmOpus) {
            Button("Använd Opus") { model = .opus }
            Button("Behåll Sonnet", role: .cancel) { model = .sonnet }
        } message: {
            Text("Opus drar betydligt mer av din användningsgräns än Sonnet. Sonnet räcker för de flesta svar och lösningar.")
        }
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
        case .running: Text("Frågar Claude …")
        case .answered(let answer): Text(verbatim: answer)
        case .failed(.notInstalled): Text("Claude Code hittades inte.")
        case .failed(.notLoggedIn): Text("Claude Code är inte inloggad. Kör claude auth login i Terminal.")
        case .failed(.notSubscription(let method)):
            Text("Avbröt: inloggningen är inte ett Claude-abonnemang (\(method)).")
        case .failed(.unsafeSession): Text("Avbröt: Claude fick verktyg som den inte ska ha.")
        case .failed: Text("Inget svar från Claude.")
        }
    }

    private func test() async {
        if case .running = status { return }
        status = .running
        do {
            let answer = try await ClaudeCLI.locate().ask("Säg hej till en student i en mening.",
                                                      model: .forTask(.connectionTest, preferred: model))
            status = .answered(answer)
        } catch {
            status = .failed(error as? ClaudeCLI.Failure)
        }
        await loadUsage()
    }

    private func loadUsage() async {
        if loadingUsage { return }
        loadingUsage = true
        usage = try? await ClaudeCLI.locate().usage()
        loadingUsage = false
    }
}
