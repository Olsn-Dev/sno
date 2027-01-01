import SwiftUI

struct IntegrationsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            AppleCalendarCard().entrance(0)
            AppleMailCard().entrance(0)
            TickTickCard().entrance(0)
            if state.campusOn { CampusCard().entrance(0) }
        }
    }
}

private struct AppleMailCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "envelope").font(.system(size: 20))
                        .foregroundStyle(Paint.accentOnStrong)
                        .frame(width: 50, height: 50)
                        .background(Paint.strong, in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Mail").font(.app(15, .semibold))
                        Text("Inkorgarna från alla konton i Mail. Snø läser bara och skickar ingenting.")
                            .font(.app(12)).foregroundStyle(Paint.muted)
                    }
                    Spacer()
                    if state.mailConnected {
                        PillButton(title: "Koppla från") { state.disconnectMail() }
                    } else {
                        PillButton(title: state.mailLoading ? "Kopplar …" : "Koppla", style: .dark) {
                            Task { await state.connectMail() }
                        }
                        .disabled(state.mailLoading)
                    }
                }
                if state.mailConnected {
                    ForEach(state.mailAccounts, id: \.self) { account in
                        HStack {
                            Text(verbatim: account).font(.app(13))
                            Spacer()
                            CapsulePicker(options: [true, false], selection: Binding(get: { state.isSchool(account: account) },
                                                                                     set: { state.setSchool($0, account: account) })) {
                                Text($0 ? "Skola" : "Privat")
                            }
                        }
                    }
                }
                if let problem = state.mailProblem {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
                }
            }
        }
    }
}

private struct AppleCalendarCard: View {
    @Environment(AppState.self) private var state
    @Environment(\.openURL) private var openURL

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "calendar").font(.system(size: 20))
                        .foregroundStyle(Paint.accentOnStrong)
                        .frame(width: 50, height: 50)
                        .background(Paint.strong, in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Kalender").font(.app(15, .semibold))
                        Text("Schemat och dina händelser. Snø läser bara och ändrar ingenting.")
                            .font(.app(12)).foregroundStyle(Paint.muted)
                    }
                    Spacer()
                    action
                }
                if state.usesRealCalendar {
                    Text("Välj färg för varje kalender, eller dölj den. Markera med Schema den som har dina lektioner, så räknas studietimmarna därifrån.")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    ForEach(state.calendars) { calendar in CalendarRow(calendar: calendar) }
                } else if state.calendarClient.access() == .denied {
                    Text("macOS ger inte Snø åtkomst. Ändra det under Integritet och säkerhet, Kalendrar.")
                        .font(.app(12)).foregroundStyle(Paint.warning)
                }
            }
        }
    }

    @ViewBuilder private var action: some View {
        if state.usesRealCalendar {
            PillButton(title: "Koppla från") { state.disconnectCalendar() }
        } else if state.calendarClient.access() == .denied {
            PillButton(title: "Öppna Systeminställningar", style: .dark) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { openURL(url) }
            }
        } else {
            PillButton(title: "Koppla", style: .dark) { Task { await state.connectCalendar() } }
        }
    }
}

private struct CalendarRow: View {
    let calendar: CalendarInfo
    @Environment(AppState.self) private var state

    var body: some View {
        let role = state.role(of: calendar)
        let hidden = role == .hidden
        HStack(spacing: 8) {
            Text(verbatim: calendar.title).font(.app(13, .medium)).lineLimit(1)
            Text(verbatim: calendar.account).font(.app(11)).foregroundStyle(Paint.muted).lineLimit(1)
            Spacer()
            PillButton(title: "Schema", icon: role == .schedule ? "checkmark" : nil, style: role == .schedule ? .dark : .light) {
                Task { await state.setSchedule(role != .schedule, of: calendar) }
            }
            .accessibilityAddTraits(role == .schedule ? .isSelected : [])
            CalendarColorMenu(calendar: calendar)
            PillButton(title: "Dold", style: hidden ? .dark : .light) { Task { await state.setColor(nil, of: calendar) } }
        }
    }
}

private struct CalendarColorMenu: View {
    let calendar: CalendarInfo
    @Environment(AppState.self) private var state
    @State private var shown = false

    var body: some View {
        let selected = state.role(of: calendar) == .hidden ? nil : state.color(of: calendar)
        Button { shown = true } label: {
            HStack(spacing: 8) {
                if let selected { swatch(selected) }
                Text(verbatim: selected?.name ?? String(localized: "Välj färg")).font(.app(13, .medium))
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }
            .padding(.horizontal, 14).frame(width: 160, height: 34)
            .background(Paint.inset, in: Capsule())
            .overlay(Capsule().strokeBorder(Paint.line))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(calendar.title): \(selected?.name ?? String(localized: "Dold"))"))
        .popover(isPresented: $shown) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(CalendarColor.allCases, id: \.self) { color in
                    Button {
                        shown = false
                        Task { await state.setColor(color, of: calendar) }
                    } label: {
                        HStack(spacing: 10) {
                            swatch(color)
                            Text(verbatim: color.name).font(.app(13))
                            Spacer()
                            if color == selected { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                        }
                        .padding(.horizontal, 10).frame(height: 30)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8).frame(width: 180)
        }
    }

    private func swatch(_ color: CalendarColor) -> some View {
        Circle().fill(CalendarColor.Fill(color: color)).frame(width: 14, height: 14)
            .overlay(Circle().strokeBorder(Paint.line))
    }
}
