import SwiftUI
import UniformTypeIdentifiers

struct RemindersCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Påminnelser").font(.app(20, .medium))
                SettingRow("Påminn mig kvällen före deadlines och tentor", isOn: Binding(
                    get: { state.remindersOn }, set: { on in Task { await state.setReminders(on) } }))
                if state.remindersOn {
                    SettingRow("Inlämningar och tentor") {
                        PillPicker(title: "Påminn även", selection: Binding(
                            get: { state.reminderLead }, set: { state.reminderLead = $0 }), options: [0, 2, 3, 7]) {
                            switch $0 {
                            case 0: String(localized: "Nej, bara kvällen före")
                            case 7: String(localized: "En vecka före")
                            default: String(localized: "\($0) dagar före")
                            }
                        }
                    }
                    SettingRow("Påminn mig om dagens nivåer kl. 17", isOn: Binding(
                        get: { state.dailyReminderOn }, set: { state.dailyReminderOn = $0 }))
                }
                if let problem = state.reminderProblem {
                    Text(verbatim: problem).font(.app(12)).foregroundStyle(Paint.warning)
                }
            }
        }
    }
}

struct BackupCard: View {
    @Environment(AppState.self) private var state
    @State private var message: String?
    @State private var chosen: URL?

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Säkerhetskopia").font(.app(20, .medium))
                HStack {
                    PillButton(title: "Spara säkerhetskopia", icon: "square.and.arrow.down", action: save)
                    PillButton(title: "Återställ från kopia", icon: "arrow.uturn.backward", action: choose)
                }
                Text("Kurser, filer, uppgifter, fokustid och utseende. Inga nycklar eller mejl. Filen är inte krypterad.")
                    .font(.app(11)).foregroundStyle(Paint.muted)
                if let message { Text(verbatim: message).font(.app(12)) }
            }
        }
        .confirmationDialog("Ersätt det som finns i Snø med säkerhetskopian?", isPresented: Binding(
            get: { chosen != nil }, set: { if !$0 { chosen = nil } })) {
            Button("Återställ och starta om", role: .destructive, action: restore)
        } message: {
            Text("Det nuvarande sparas undan i appens datamapp.")
        }
    }

    private var backup: Backup { Backup(folder: AppIdentity.folder) }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "Sno-kopia-\(Date.now.formatted(.iso8601.year().month().day())).zip"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            state.logFocus()
            try backup.write(to: url, defaults: .standard)
            message = String(localized: "Säkerhetskopian är sparad.")
        } catch {
            message = error.localizedDescription
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        if panel.runModal() == .OK { chosen = panel.url }
    }

    private func restore() {
        guard let chosen else { return }
        do {
            try backup.prepareRestore(from: chosen)
            Installer.relaunch(Bundle.main.bundleURL)
        } catch {
            message = error.localizedDescription
        }
    }
}
