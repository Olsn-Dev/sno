import SwiftUI

extension AppState {
    /// A new version may look like a new app to macOS, which then asks for its permissions again.
    func noteVersion(_ current: String) {
        let last = defaults.string(forKey: "lastVersion")
        // No stored version and a seen tutorial means an update from before the version was stored.
        let updated = last.map { $0 != current } ?? tutorialSeen
        awaitingPermissions = updated && (tickTickConnected || feed != nil || calendarConnected || mailConnected)
        if !awaitingPermissions { defaults.set(current, forKey: "lastVersion") }
    }

    /// The student has read the notice, so macOS may ask now.
    func continueAfterUpdate(current: String = Updates.currentVersion) async {
        awaitingPermissions = false
        defaults.set(current, forKey: "lastVersion")
        if calendarConnected {
            _ = await calendarClient.requestAccess()
            await refreshCalendar()
        }
        // Reads the key, which is what brings up the keychain question.
        await refreshTickTick(asked: true)
        await refreshFeed(asked: true)
        await refreshMail(asked: true)
    }
}

struct PermissionNotice: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Mascot(pose: .welcoming, size: 64)
                Text("Snø är uppdaterad").font(.app(20, .medium))
            }
            Text("macOS kan nu be dig om lov igen. Det är normalt efter en uppdatering.").font(.app(13))
            if state.tickTickConnected || state.feed != nil {
                Label("Nyckelringen: skriv lösenordet till din Mac och välj Tillåt alltid.", systemImage: "key")
                    .font(.app(13))
            }
            if state.calendarConnected || state.mailConnected {
                Label("Kalender och Mail: tillåt, om macOS frågar.", systemImage: "calendar")
                    .font(.app(13))
            }
            HStack {
                Spacer()
                PillButton(title: "OK", style: .dark) { Task { await state.continueAfterUpdate() } }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}
