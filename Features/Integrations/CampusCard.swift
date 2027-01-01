import SwiftUI

struct CampusCard: View {
    @Environment(AppState.self) private var state
    @State private var address = ""
    @State private var token = ""
    @State private var confirmOff = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "graduationcap").font(.system(size: 20))
                        .foregroundStyle(Paint.accentOnStrong)
                        .frame(width: 50, height: 50)
                        .background(Paint.strong, in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kursplattform").font(.app(15, .semibold))
                        if let campus = state.campus {
                            Text("\(campus.host) · hämtat \(Swedish.string(campus.synced, .dateTime.day().month().hour().minute()))")
                                .font(.app(12)).foregroundStyle(Paint.muted)
                        } else {
                            Text("Kurser, inlämningar, betyg och anslag. Snø läser bara.")
                                .font(.app(12)).foregroundStyle(Paint.muted)
                        }
                    }
                    Spacer()
                    if state.campus != nil {
                        PillButton(title: state.campusSyncing ? "Hämtar …" : "Synka nu") { Task { await state.syncCampus() } }
                        PillButton(title: "Koppla från") { confirmOff = true }
                    }
                }
                if state.campus == nil {
                    HStack(spacing: 10) {
                        TextField("Adressen till kursplattformen, från webbläsaren", text: $address).snoField()
                        SecureField("Din åtkomsttoken", text: $token).snoField()
                        PillButton(title: state.campusSyncing ? "Kopplar …" : "Koppla", style: .dark) {
                            Task {
                                if await state.connectCampus(address: address, token: token) { token = "" }
                            }
                        }
                        .disabled(state.campusSyncing || address.isEmpty || token.isEmpty)
                    }
                    Text("Bara för eget bruk. Nyckeln ger samma åtkomst som din inloggning, så dela den aldrig. Den sparas i Nyckelhanteraren och skickas bara till adressen ovan.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
                if let campus = state.campus {
                    Text("Välj var varje kurs ska visas. I en egen kurs behåller du material, chattar och plan.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    ForEach(campus.courses, id: \.key) { place($0) }
                }
                CampusGoodbye()
                if let problem = state.campusProblem {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
                }
            }
        }
        .confirmationDialog("Koppla från kursplattformen?", isPresented: $confirmOff) {
            Button("Koppla från", role: .destructive) { state.disconnectCampus() }
        } message: {
            Text("Nyckeln och det som hämtats tas bort från den här datorn. Dina egna kurser och ditt material är kvar.")
        }
    }

    private func place(_ found: CampusCourse) -> some View {
        let place = state.campusPlace(of: found.key)
        let own = state.courses.filter { !$0.id.hasPrefix("campus:") }
        return HStack {
            Text(verbatim: found.name).font(.app(13)).lineLimit(1)
            Spacer()
            PillMenu {
                Button("Egen kurs i Snø") { state.placeCampus(found.key, in: found.key) }
                if !own.isEmpty {
                    Divider()
                    ForEach(own) { course in Button(course.name) { state.placeCampus(found.key, in: course.id) } }
                    Divider()
                }
                Button("Visa inte") { state.placeCampus(found.key, in: nil) }
            } label: {
                if place == nil {
                    Text("Visas inte")
                } else if place == found.key {
                    Text("Egen kurs i Snø")
                } else {
                    Text("Visas i \(own.first { $0.id == place }?.name ?? "")")
                }
            }
        }
    }
}
