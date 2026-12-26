import SwiftUI

struct IntegrationsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 18) {
            Text("Apple Kalender och Mail går att koppla. Övriga kort visar demodata.")
                .font(.app(12)).foregroundStyle(Paint.muted)
            AppleCalendarCard().entrance(0)
            AppleMailCard().entrance(0)
            CanvasCard().entrance(0)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 3), spacing: 18) {
                // Calendar, TimeEdit and Canvas are covered by the real cards above.
                ForEach(Array($state.services.filter { !["Apple Kalender", "TimeEdit", "Canvas (Studium)", "Gmail", "Microsoft 365", "Outlook"].contains($0.wrappedValue.name) }.enumerated()),
                        id: \.element.id) { index, $service in
                    card($service).entrance(index)
                }
            }
        }
    }

    private func card(_ service: Binding<Service>) -> some View {
        let item = service.wrappedValue
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: item.icon).font(.system(size: 20))
                        .foregroundStyle(item.enabled ? Paint.accentOnStrong : .onStrong)
                        .frame(width: 50, height: 50)
                        .background(Paint.strong.opacity(item.enabled ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.app(15, .semibold))
                        Text(item.subtitle).font(.app(12)).foregroundStyle(Paint.muted)
                    }
                    Spacer(minLength: 4)
                    Toggle(isOn: service.enabled) { Text(item.name) }.labelsHidden().toggleStyle(.switch).tint(Paint.accentInk)
                }
                Label {
                    item.enabled ? Text(item.effect) : Text("Pausad. Inget synkas förrän du slår på den.")
                } icon: {
                    Image(systemName: item.enabled ? "checkmark" : "pause")
                }
                .font(.app(12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Paint.inset, in: RoundedRectangle(cornerRadius: 15))
                VStack(spacing: 6) {
                    HStack {
                        Text("Synkhälsa").foregroundStyle(Paint.muted)
                        Spacer()
                        Text(item.health, format: .percent.precision(.fractionLength(0))).bold()
                    }
                    .font(.app(12))
                    ProgressView(value: item.health).tint(item.health > 0.9 ? Paint.ink : .accentInk)
                }
                Divider()
                HStack {
                    Text("Synkad \(Swedish.string(item.lastSynced, .dateTime.day().month(.abbreviated).hour().minute()))")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    Spacer()
                    PillButton(title: "Synka nu") { service.wrappedValue.lastSynced = .now }
                        .disabled(!item.enabled)
                        .opacity(item.enabled ? 1 : 0.45)
                }
            }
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
                    Text("Välj färg för varje kalender, eller dölj den.")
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
