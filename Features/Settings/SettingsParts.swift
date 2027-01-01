import SwiftUI

/// The groups on the settings page.
enum SettingsGroup: CaseIterable, Identifiable {
    case look, study, reminders, integrations, data

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .look: "Utseende"
        case .study: "Snø och plugg"
        case .reminders: "Påminnelser och notch"
        case .integrations: "Integrationer"
        case .data: "Data och hjälp"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .look: "Tema, zoom och språk"
        case .study: "AI, röst och hur Snø lär ut"
        case .reminders: "När Snø hör av sig"
        case .integrations: "Kalendrar, mejl och TickTick"
        case .data: "Säkerhetskopia och kortkommandon"
        }
    }

    var icon: String {
        switch self {
        case .look: "paintpalette"
        case .study: "graduationcap"
        case .reminders: "bell"
        case .integrations: "link"
        case .data: "externaldrive"
        }
    }
}

/// One setting: what it is, what it does and its control.
struct SettingRow<Control: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @ViewBuilder let control: Control

    init(_ title: LocalizedStringKey, _ detail: LocalizedStringKey? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(13, .semibold))
                if let detail { Text(detail).font(.app(11)).foregroundStyle(Paint.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            control
        }
        .padding(14)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 18))
    }
}

extension SettingRow where Control == SettingSwitch {
    init(_ title: LocalizedStringKey, _ detail: LocalizedStringKey? = nil, isOn: Binding<Bool>) {
        self.init(title, detail) { SettingSwitch(title: title, isOn: isOn) }
    }
}

struct SettingSwitch: View {
    let title: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(Paint.accentInk)
    }
}

/// How Snø teaches and talks.
struct TeachingCard: View {
    @Environment(AppState.self) private var state
    @AppStorage(Figure.key) private var draws = false
    @AppStorage("webSearch") private var webSearch = true
    @AppStorage(StudyStore.refreshKey) private var refreshLevels = true
    @AppStorage(SnowVoice.key) private var voice = SnowVoice.standard
    @AppStorage(SnowAttitude.key) private var attitude = SnowAttitude.standard

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Så lär Snø ut").font(.app(20, .medium))
                SettingRow("Lär känna mig",
                           "Snø sparar det som hjälper dig att plugga, till exempel hur du lär dig bäst, och skickar det till \(state.aiProvider.name) med dina frågor. Du ser och ändrar allt i profilen.") {
                    PillButton(title: "Visa listan") { state.page = .profile }
                    StudentMemorySwitch()
                }
                SettingRow("Rita när Snø förklarar",
                           "Figurer, grafer och scheman i chatten. Svaren tar längre tid och använder mer av din gräns. Knappen Rita det fungerar ändå.",
                           isOn: $draws)
                SettingRow("Sök på webben när svaret inte finns i materialet",
                           "Bara frågan, med det ur chatten som behövs för att förstå den, och kursens namn skickas till sökningen. Ingen text ur materialet.",
                           isOn: $webSearch)
                SettingRow("Repetera klarade nivåer", "En nivå på banan bleknar efter två veckor", isOn: $refreshLevels)
                SettingRow("Röst och personlighet", "Gäller chatten. Rättningen är lika noggrann, hur Snø än pratar.") {
                    PillPicker(title: "Röst", selection: $voice, options: SnowVoice.allCases, name: { $0.name })
                    PillPicker(title: "Personlighet", selection: $attitude, options: SnowAttitude.allCases, name: { $0.name })
                }
            }
        }
    }
}

struct NotchSettingsCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Notch").font(.app(20, .medium))
                SettingRow("Snø i notchen", "Meny vid skärmens överkant. Snø ligger kvar när fönstret stängs.", isOn: $state.notchOn)
                if state.notchOn {
                    SettingRow("Följ musiken", "Staplarna rör sig efter ljudet. Kräver att Snø får spela in systemljud.",
                               isOn: $state.notchFollowsMusic)
                    SettingRow("Öppna efter", "Hur länge muspekaren vilar på notchen") { delaySlider("Öppna efter", $state.notchOpenDelay) }
                    SettingRow("Samma fördröjning för stängning", "Notchen stänger lika snabbt som den öppnar",
                               isOn: $state.notchCloseAsOpen)
                    if !state.notchCloseAsOpen {
                        SettingRow("Stäng efter", "Hur länge muspekaren har lämnat menyn") { delaySlider("Stäng efter", $state.notchCloseDelay) }
                    }
                }
            }
        }
    }

    /// 0 to 1 second in tenths. Rounded here, since a slider with steps draws a mark for each.
    private func delaySlider(_ label: LocalizedStringKey, _ seconds: Binding<Double>) -> some View {
        HStack(spacing: 10) {
            Slider(value: Binding(get: { seconds.wrappedValue }, set: { seconds.wrappedValue = ($0 * 10).rounded() / 10 }),
                   in: 0...1) { Text(label) }
                .labelsHidden()
                .tint(Paint.accentInk)
                .frame(width: 170)
            Group {
                if seconds.wrappedValue == 0 {
                    Text("Direkt")
                } else {
                    Text("\(seconds.wrappedValue.formatted(.number.precision(.fractionLength(1)))) s")
                }
            }
            .font(.app(12)).monospacedDigit().frame(width: 48, alignment: .trailing)
        }
    }
}

struct HelpCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Kortkommandon").font(.app(20, .medium))
                shortcut("⌘K", "Sök")
                shortcut("N", "Ny uppgift")
                shortcut("1–9", "Hoppa till sida")
                shortcut("Esc", "Stäng rutan")
                shortcut("⌘↩", "Skicka mejl")
                HStack(spacing: 14) {
                    PillButton(title: "Visa guiden", icon: "questionmark.circle") { state.overlay = .tutorial }
                    Link(destination: Updates.newIssue) {
                        Label("Rapportera ett fel eller en idé", systemImage: "exclamationmark.bubble").font(.app(13, .medium))
                    }
                    .help("Öppnar ett nytt ärende på GitHub. Det kräver ett GitHub-konto.")
                }
            }
        }
    }

    private func shortcut(_ keys: String, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            Text(verbatim: keys).font(.app(11, .bold))
                .frame(width: 60, height: 22)
                .background(Paint.ink.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
            Text(title).font(.app(13))
            Spacer()
        }
        .padding(10)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// What may be sent to the AI, and how much there is.
struct DataCard: View {
    @Environment(AppState.self) private var state
    @State private var confirmReset = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Data").font(.app(20, .medium))
                if state.hasOwnData {
                    SettingRow("Skicka uppgifter, händelser och inlämningar till \(state.aiProvider.name) när jag frågar Snø",
                               isOn: Binding(get: { state.calendarToClaude == true }, set: { state.calendarToClaude = $0 }))
                }
                if state.mailConnected {
                    SettingRow("Skicka mejlens ämnesrader och avsändare till \(state.aiProvider.name) när jag frågar om mejl",
                               isOn: Binding(get: { state.mailToClaude == true }, set: { state.mailToClaude = $0 }))
                }
                Text("\(state.courses.count) kurser · \(state.tasks.count) uppgifter · \(state.events.count) händelser · \(state.mails.count) mejl")
                    .font(.app(12)).foregroundStyle(Paint.muted)
                if !state.isLive {
                    PillButton(title: "Återställ demodata", icon: "arrow.counterclockwise") { confirmReset = true }
                }
            }
        }
        .confirmationDialog("Återställ demodata? Dina egna kurser behålls.", isPresented: $confirmReset) {
            Button("Återställ", role: .destructive) { state.reset() }
        }
    }
}
