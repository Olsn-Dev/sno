import SwiftUI

/// The calendar of the course platform, read straight from its link.
struct CalendarFeedCard: View {
    @Environment(AppState.self) private var state
    @State private var address = ""

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "graduationcap").font(.system(size: 20))
                        .foregroundStyle(Paint.accentOnStrong)
                        .frame(width: 50, height: 50)
                        .background(Paint.strong, in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kurskalender").font(.app(15, .semibold))
                        Group {
                            if let feed = state.feed {
                                Text("\(feed.host) · hämtat \(Swedish.string(feed.read, .dateTime.day().month().hour().minute())) · \(feed.events.count) händelser")
                            } else {
                                Text("Inlämningar och händelser från din kursplattform. Snø läser bara.")
                            }
                        }
                        .font(.app(12)).foregroundStyle(Paint.muted)
                    }
                    Spacer()
                    if state.feed != nil {
                        PillButton(title: state.feedSyncing ? "Hämtar …" : "Synka nu") { Task { await state.refreshFeed(asked: true) } }
                            .disabled(state.feedSyncing)
                        PillButton(title: "Koppla från") { state.disconnectFeed() }
                    }
                }
                if state.feed == nil {
                    HStack(spacing: 10) {
                        SecureField("Klistra in kalenderlänken", text: $address).snoField().onSubmit(connect)
                        PillButton(title: state.feedSyncing ? "Kopplar …" : "Koppla", style: .dark, action: connect)
                            .disabled(state.feedSyncing || address.isEmpty)
                    }
                    Text("Länken finns oftast i kursplattformens kalender, som Kalenderflöde. Den som har länken kan se din kalender, så dela den inte. Den sparas i Nyckelhanteraren.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
                if let problem = state.feedProblem {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
                }
            }
        }
    }

    private func connect() {
        Task { if await state.connectFeed(address) { address = "" } }
    }
}
