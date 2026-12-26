import SwiftUI

struct TickTickCard: View {
    @Environment(AppState.self) private var state
    @State private var token = ""

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    EmblemButton(key: Emblem.tickTickKey, size: 50)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TickTick").font(.app(15, .semibold))
                        Text("Snø hämtar dina uppgifter, lägger in nya och bockar av. Inget annat ändras eller raderas.")
                            .font(.app(12)).foregroundStyle(Paint.muted)
                    }
                    Spacer()
                    if state.tickTickConnected {
                        PillButton(title: state.tickTickSyncing ? "Hämtar …" : "Uppdatera", icon: "arrow.clockwise") {
                            Task { await state.refreshTickTick(asked: true) }
                        }
                        PillButton(title: "Koppla från") { state.disconnectTickTick() }
                    }
                }
                if state.tickTickConnected {
                    HStack {
                        Text("Nya uppgifter hamnar i").font(.app(13))
                        Spacer()
                        Picker("Nya uppgifter hamnar i", selection: Binding(get: { state.tickTickList },
                                                                            set: {
                            state.tickTickList = $0
                            Task { await state.refreshTickTick(asked: true) }
                        })) {
                            Text("Välj lista").tag(String?.none)
                            ForEach(state.tickTickLists.filter(\.isWritable)) { list in
                                Text(verbatim: list.name).tag(Optional(list.id))
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    if state.tickTickList == nil {
                        Text("Tills du har valt en lista sparas nya uppgifter bara i Snø.")
                            .font(.app(11)).foregroundStyle(Paint.warning)
                    }
                    Toggle("Visa även uppgifter i delade listor som inte är tilldelade någon", isOn: Binding(
                        get: { state.tickTickUnassigned },
                        set: {
                            state.tickTickUnassigned = $0
                            Task { await state.refreshTickTick(asked: true) }
                        }))
                        .font(.app(13))
                    if let summary = state.tickTickSummary {
                        Text(verbatim: summary).font(.app(11)).foregroundStyle(Paint.muted)
                    }
                } else {
                    Text("Skapa en personlig API-nyckel i TickTick på webben: din bild, Settings, Account, API Token. Klistra in den här. Den sparas i Nyckelhanteraren.")
                        .font(.app(12)).foregroundStyle(Paint.muted)
                    HStack {
                        SecureField("API-nyckel", text: $token)
                            .snoField()
                            .onSubmit(connect)
                        PillButton(title: state.tickTickSyncing ? "Kopplar …" : "Koppla", style: .dark, action: connect)
                            .disabled(state.tickTickSyncing || token.isEmpty)
                    }
                }
                if let problem = state.tickTickProblem {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
                }
            }
        }
    }

    private func connect() {
        Task {
            if await state.connectTickTick(token: token) { token = "" }
        }
    }
}
