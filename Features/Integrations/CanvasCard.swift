import SwiftUI

struct CanvasCard: View {
    /// Off until the university has answered whether students may use their own access token.
    static let available = false

    @Environment(AppState.self) private var state
    @State private var address = ""
    @State private var token = ""

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "graduationcap").font(.system(size: 20))
                        .foregroundStyle(Paint.accentOnStrong)
                        .frame(width: 50, height: 50)
                        .background(Paint.strong, in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Canvas (Studium)").font(.app(15, .semibold))
                        if let canvas = state.canvas {
                            Text("\(canvas.host) · hämtat \(Swedish.string(canvas.synced, .dateTime.day().month().hour().minute()))")
                                .font(.app(12)).foregroundStyle(Paint.muted)
                        } else {
                            Text("Kurser, inlämningar, betyg, anslag och kursfiler. Snø läser bara.")
                                .font(.app(12)).foregroundStyle(Paint.muted)
                        }
                    }
                    Spacer()
                    if !Self.available {
                        Text("Kommer snart").font(.app(12, .medium))
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(Paint.inset, in: Capsule())
                    }
                    if state.canvas != nil {
                        PillButton(title: state.canvasSyncing ? "Hämtar …" : "Synka nu") { Task { await state.syncCanvas() } }
                        PillButton(title: "Koppla från") { state.disconnectCanvas() }
                    }
                }
                if Self.available, state.canvas == nil {
                    HStack(spacing: 10) {
                        TextField("Adressen till Studium, från webbläsaren", text: $address).snoField()
                        SecureField("Din åtkomsttoken", text: $token).snoField()
                        PillButton(title: state.canvasSyncing ? "Kopplar …" : "Koppla", style: .dark) {
                            Task {
                                if await state.connectCanvas(address: address, token: token) { token = "" }
                            }
                        }
                        .disabled(state.canvasSyncing || address.isEmpty || token.isEmpty)
                    }
                    Text("Bara för eget bruk. Nyckeln ger samma åtkomst som din inloggning, så dela den aldrig. Den sparas i Nyckelhanteraren.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
                if let problem = state.canvasProblem {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
                }
            }
        }
    }
}
