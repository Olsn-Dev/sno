import SwiftUI

/// A short tour of the app, told by Snø. Shown on the first launch and from Settings.
struct TutorialSheet: View {
    private struct Step {
        let pose: MascotPose
        let title: LocalizedStringKey
        let text: LocalizedStringKey
    }

    private static let steps = [
        Step(pose: .waving, title: "Hej, jag är Snø!",
             text: "Här samlar du studierna i ett fönster. Koppla dina konton under Inställningar, Integrationer. Tills dess visas exempel."),
        Step(pose: .reading, title: "Kurser",
             text: "Lägg till en kurs med Ny kurs. Under Plugg drar du in PDF:er som gamla tentor och anteckningar, chattar om materialet, får dina lösningar rättade och tränar inför tentan."),
        Step(pose: .walking, title: "Kalender",
             text: "Koppla Apple Kalender under Inställningar, Integrationer. Appen bara läser. Välj en färg för varje kalender, eller dölj den."),
        Step(pose: .thinking, title: "Fråga mig",
             text: "Klicka på mig vid rubriken på vilken sida som helst, eller tryck ⌘J. Knapparna svarar direkt utan AI. Frågor du skriver själv skickas till den AI du valt i Inställningar."),
        Step(pose: .running, title: "Genvägar",
             text: "N skapar en ny uppgift, ⌘K söker, 1–9 byter sida och Esc stänger rutor."),
        Step(pose: .cheering, title: "Klart!",
             text: "Mina AI-svar går via din egen inloggning i Claude Code eller Antigravity och räknas mot din gräns. Under Inställningar väljer du vilken, ser hur mycket som är använt, ändrar tema och zoom och öppnar guiden igen."),
    ]

    @Environment(AppState.self) private var state
    @State private var index = 0

    var body: some View {
        let step = Self.steps[index]
        let last = index == Self.steps.count - 1
        VStack(spacing: 14) {
            Mascot(pose: step.pose, size: 130)
            Text(step.title).font(.app(24, .medium))
            Text(step.text).font(.app(14)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 70, alignment: .top)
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

extension AppState {
    /// Opens the tour by itself once.
    func showTutorialIfNew() {
        guard !tutorialSeen else { return }
        tutorialSeen = true
        overlay = .tutorial
    }
}
