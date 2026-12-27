import SwiftUI

/// A short tour of the app, told by Snø. Shown on the first launch and from Settings.
struct TutorialSheet: View {
    private struct Step {
        let pose: MascotPose
        let title: LocalizedStringKey
        let text: LocalizedStringKey
        var connectsAI = false
    }

    private static let steps = [
        Step(pose: .waving, title: "Hej, jag är Snø!",
             text: "Här samlar du studierna i ett fönster. Koppla dina konton under Inställningar, Integrationer. Tills dess visas exempel."),
        Step(pose: .reading, title: "Kurser",
             text: "Lägg till en kurs med Ny kurs, så leder jag dig vidare. Sedan kan du chatta om materialet, få dina lösningar rättade och träna inför tentan."),
        Step(pose: .walking, title: "Kalender",
             text: "Koppla Apple Kalender under Inställningar, Integrationer. Appen bara läser. Välj en färg för varje kalender, eller dölj den."),
        Step(pose: .determined, title: "Koppla en AI",
             text: "Plugghjälpen och dina egna frågor till mig kräver Claude eller Gemini. Det räcker med en.",
             connectsAI: true),
        Step(pose: .thinking, title: "Fråga mig",
             text: "Klicka på mig vid rubriken på vilken sida som helst, eller tryck ⌘J. Knapparna svarar direkt utan AI. Frågor du skriver själv skickas till den AI du valt i Inställningar."),
        Step(pose: .running, title: "Genvägar",
             text: "⌘F söker, ⌘N skapar en ny uppgift, ⇧⌘N en ny kurs, ⌘1–5 byter sida och Esc stänger rutor. Resten hittar du i menyraden."),
        Step(pose: .cheering, title: "Klart!",
             text: "Mina AI-svar går via din egen inloggning i Claude Code eller Antigravity och räknas mot din gräns. Under Inställningar väljer du vilken, ser hur mycket som är använt, ändrar tema och zoom och öppnar guiden igen."),
    ]

    @Environment(AppState.self) private var state
    @State private var index = 0

    var body: some View {
        let step = Self.steps[index]
        let last = index == Self.steps.count - 1
        VStack(spacing: 14) {
            Mascot(pose: step.pose, size: step.connectsAI ? 80 : 130)
            Text(step.title).font(.app(24, .medium))
            Text(step.text).font(.app(14)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: step.connectsAI ? nil : 70, alignment: .top)
            if step.connectsAI { AIGuide() }
            HStack(spacing: 6) {
                ForEach(Self.steps.indices, id: \.self) { dot in
                    Circle().fill(dot == index ? Paint.accentInk : .line).frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Steg \(index + 1) av \(Self.steps.count)"))
            HStack {
                if index > 0 {
                    PillButton(title: "Tillbaka") { index -= 1 }
                } else {
                    PillButton(title: "Hoppa över") { state.overlay = nil }
                }
                Spacer()
                PillButton(title: last ? "Sätt igång" : "Nästa", style: .dark) {
                    if last { state.overlay = nil } else { index += 1 }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(8)
    }
}

/// How to install and log in to each AI, with the commands to paste into Terminal.
private struct AIGuide: View {
    @State private var provider = AIProvider.claude
    /// Where the program was found, nil when it is not installed.
    @State private var found: URL?
    @State private var copied: String?

    private var install: String {
        switch provider {
        case .claude: "curl -fsSL https://claude.ai/install.sh | bash"
        case .antigravity: "curl -fsSL https://antigravity.google/cli/install.sh | bash"
        }
    }

    /// The whole path, since a new installation is not always found by name.
    private var logIn: String {
        let name = provider == .claude ? "claude" : "agy"
        let path = found.map { ($0.path as NSString).abbreviatingWithTildeInPath } ?? "~/.local/bin/\(name)"
        return provider == .claude ? "\(path) auth login" : "\(path) login"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CapsulePicker(options: AIProvider.allCases, selection: $provider) { Text(verbatim: $0.title) }
                .frame(maxWidth: .infinity)
            Text(provider == .claude
                 ? "Kräver ett betalt Claude-abonnemang, till exempel Pro. Gratiskontot räcker inte."
                 : "Kräver ett Google-konto. Hur mycket du kan fråga beror på din plan.")
                .font(.app(12))
            if found != nil {
                Label("Programmet finns redan på din Mac. Logga in om du inte har gjort det.", systemImage: "checkmark.circle")
                    .font(.app(12))
            } else {
                Text("1. Öppna Terminal, klistra in och tryck retur för att installera:").font(.app(12, .semibold))
                command(install)
            }
            Text(found != nil ? "Logga in i Terminal:" : "2. Logga in. En webbsida öppnas:").font(.app(12, .semibold))
            command(logIn)
            Text("Välj sedan \(provider.title) under Inställningar och tryck Testa anslutningen.")
                .font(.app(12)).foregroundStyle(Paint.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: check)
        .onChange(of: provider) { check() }
        // Back from Terminal.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in check() }
    }

    private func check() {
        found = switch provider {
        case .claude: try? ClaudeCLI.locate().executable
        case .antigravity: try? AntigravityCLI.locate().executable
        }
    }

    private func command(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            CircleButton(icon: copied == text ? "checkmark" : "doc.on.doc", label: "Kopiera kommandot", size: 28) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                copied = text
            }
        }
        .padding(10)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 12))
    }
}

extension AppState {
    /// Opens the tour by itself once.
    func showTutorialIfNew() {
        guard !tutorialSeen else { return }
        tutorialSeen = true
        overlay = .tutorial
    }
}
