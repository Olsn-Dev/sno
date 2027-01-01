import CryptoKit
import SwiftUI

/// Functions that are not for everyone. They are shown only on a Mac where the code has been entered.
enum DeveloperAccess {
    /// Only the SHA-256 of the code is kept here.
    private static let digest = "8e333951287dca3e06fd05b9f18d6e566d466fbf2dd22156b4a71d794777382c"

    static func opens(_ code: String, digest: String = digest) -> Bool {
        hash(code.trimmingCharacters(in: .whitespacesAndNewlines)) == digest
    }

    static func hash(_ code: String) -> String {
        SHA256.hash(data: Data(code.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// In Settings. It says nothing of what the code opens.
struct DeveloperCard: View {
    @Environment(AppState.self) private var state
    @State private var entering = false
    @State private var code = ""
    @State private var wrong = false
    @State private var confirmOff = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Utvecklarfunktioner").font(.app(20, .medium))
                    Spacer()
                    if state.developerUnlocked {
                        PillButton(title: "Lås") {
                            if state.campusOn { confirmOff = true } else { state.developerUnlocked = false }
                        }
                    } else if !entering {
                        PillButton(title: "Ange kod", icon: "lock") { entering = true }
                    }
                }
                if state.developerUnlocked {
                    Toggle("Kursplattform för eget bruk", isOn: Binding(get: { state.campusOn }, set: { on in
                        if on { state.campusOn = true } else if state.campus != nil { confirmOff = true } else { state.turnOffCampus() }
                    }))
                    .font(.app(13))
                    Text("Bara med din egen nyckel och ditt eget konto. Kortet finns under Integrationer.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                } else if entering {
                    HStack(spacing: 10) {
                        SecureField("Ange kod", text: $code).snoField().frame(width: 260).onSubmit(open)
                        PillButton(title: "Lås upp", style: .dark, action: open).disabled(code.isEmpty)
                    }
                    if wrong { Text("Koden gäller inte.").font(.app(12)).foregroundStyle(Paint.warning) }
                }
                CampusGoodbye()
            }
        }
        .onChange(of: code) { if !code.isEmpty { wrong = false } }
        .confirmationDialog("Stäng av kursplattformen?", isPresented: $confirmOff) {
            Button("Stäng av och ta bort", role: .destructive) { state.turnOffCampus() }
        } message: {
            Text("Nyckeln och det som hämtats tas bort från den här datorn. Dina egna kurser och ditt material är kvar.")
        }
    }

    private func open() {
        wrong = !DeveloperAccess.opens(code)
        code = ""
        guard !wrong else { return }
        state.developerUnlocked = true
        entering = false
    }
}

/// The key is gone from the Mac but still works, until it is removed where it was made.
struct CampusGoodbye: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if state.campusKeyLeft {
            HStack(spacing: 10) {
                Label("Nyckeln är borttagen från datorn men gäller fortfarande i kursplattformen. Ta bort den där också, under Konto och Inställningar.",
                      systemImage: "key").font(.app(12)).foregroundStyle(Paint.warning)
                PillButton(title: "Klart") { state.campusKeyLeft = false }
            }
        }
    }
}
