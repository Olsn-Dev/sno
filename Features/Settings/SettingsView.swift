import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var study
    @State private var confirmReset = false
    @AppStorage(Hours.key) private var wholeHours = false
    @AppStorage(StudyStore.refreshKey) private var refreshLevels = true
    @State private var language = AppLanguage.chosen() ?? AppLanguage.current

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Inställningar"), subtitle: Text("Tema, zoom, data och kopplingar.")) {
                CapsulePicker(options: [false, true], selection: $state.showsIntegrations) {
                    Text($0 ? "Integrationer" : "Allmänt")
                }
            }
            if state.showsIntegrations {
                IntegrationsView()
            } else {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Din Snø").font(.app(20, .medium))
                    HStack(spacing: 10) {
                        ForEach(MascotStyle.allCases) { styleButton($0) }
                    }
                }
            }
            HStack(alignment: .top, spacing: 18) {
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Tema och zoom").font(.app(20, .medium))
                        HStack {
                            ForEach(ThemeChoice.allCases) { choice in
                                themeButton(choice)
                            }
                        }
                        row("Zoom", "Mindre värde visar mer av tavlan") {
                            CapsulePicker(options: AppState.zoomLevels, selection: $state.zoom) {
                                Text($0, format: .percent.precision(.fractionLength(0)))
                            }
                        }
                        row("Språk", "Gäller efter att Snø har startats om") {
                            HStack {
                                CapsulePicker(options: AppLanguage.allCases, selection: $language) { Text(verbatim: $0.name) }
                                    .onChange(of: language) { AppLanguage.choose(language) }
                                if language != AppLanguage.current {
                                    PillButton(title: "Starta om", style: .dark) { Installer.relaunch(Bundle.main.bundleURL) }
                                }
                            }
                        }
                        row("Kalenderns höjd", "Hela veckan i fönstret, eller större rader som du scrollar") {
                            CapsulePicker(options: CalendarHeight.allCases, selection: $state.calendarHeight) { Text($0.name) }
                        }
                        row("Avrunda timmar", "Visa 4 h i stället för 3,8 h") { toggle("Avrunda timmar", $wholeHours) }
                        row("Repetera klarade nivåer", "En nivå på banan bleknar efter två veckor") {
                            toggle("Repetera klarade nivåer", $refreshLevels)
                        }
                        row("Bakgrundsljus", "Sken och norrsken på himlen") { toggle("Bakgrundsljus", $state.aura) }
                        row("Snø i notchen", "Meny vid skärmens överkant. Snø ligger kvar när fönstret stängs.") {
                            toggle("Snø i notchen", $state.notchOn)
                        }
                        if state.notchOn {
                            row("Följ musiken", "Staplarna rör sig efter ljudet. Kräver att Snø får spela in systemljud.") {
                                toggle("Följ musiken", $state.notchFollowsMusic)
                            }
                            row("Öppna efter", "Hur länge muspekaren vilar på notchen") {
                                delaySlider("Öppna efter", $state.notchOpenDelay)
                            }
                            row("Samma fördröjning för stängning", "Notchen stänger lika snabbt som den öppnar") {
                                toggle("Samma fördröjning för stängning", $state.notchCloseAsOpen)
                            }
                            if !state.notchCloseAsOpen {
                                row("Stäng efter", "Hur länge muspekaren har lämnat menyn") {
                                    delaySlider("Stäng efter", $state.notchCloseDelay)
                                }
                            }
                        }
                        row("Minska rörelse", "Hoppa över animationerna. Systeminställningen gäller alltid.") {
                            toggle("Minska rörelse", $state.reducedMotion)
                        }
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Kortkommandon").font(.app(20, .medium))
                        shortcut("⌘K", "Sök")
                        shortcut("N", "Ny uppgift")
                        shortcut("1–9", "Hoppa till sida")
                        shortcut("Esc", "Stäng rutan")
                        shortcut("⌘↩", "Skicka mejl")
                        PillButton(title: "Visa guiden", icon: "questionmark.circle") { state.overlay = .tutorial }
                        Link(destination: Updates.newIssue) {
                            Label("Rapportera ett fel eller en idé", systemImage: "exclamationmark.bubble").font(.app(13, .medium))
                        }
                        .help("Öppnar ett nytt ärende på GitHub. Det kräver ett GitHub-konto.")
                    }
                }
                .frame(width: 420)
            }
            .fixedSize(horizontal: false, vertical: true)
            .entrance(0)
            SafetyCard()
                .fixedSize(horizontal: false, vertical: true)
                .entrance(1)
            CladeSettingsCard()
                .fixedSize(horizontal: false, vertical: true)
                .entrance(1)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Data").font(.app(20, .medium))
                    if state.hasOwnData {
                        Toggle("Skicka uppgifter, händelser och inlämningar till \(state.aiProvider.name) när jag frågar Snø", isOn: Binding(
                            get: { state.calendarToClaude == true }, set: { state.calendarToClaude = $0 }))
                            .font(.app(13))
                    }
                    if state.mailConnected {
                        Toggle("Skicka mejlens ämnesrader och avsändare till \(state.aiProvider.name) när jag frågar om mejl", isOn: Binding(
                            get: { state.mailToClaude == true }, set: { state.mailToClaude = $0 }))
                            .font(.app(13))
                    }
                    Text("\(state.courses.count) kurser · \(state.tasks.count) uppgifter · \(state.events.count) händelser · \(state.mails.count) mejl")
                        .font(.app(12)).foregroundStyle(Paint.muted)
                    if !state.isLive {
                        PillButton(title: "Återställ demodata", icon: "arrow.counterclockwise") { confirmReset = true }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .entrance(1)
            DeveloperCard()
                .fixedSize(horizontal: false, vertical: true)
                .entrance(1)
            }
        }
        .confirmationDialog("Återställ demodata? Dina egna kurser behålls.", isPresented: $confirmReset) {
            Button("Återställ", role: .destructive) { state.reset() }
        }
    }

    private func styleButton(_ style: MascotStyle) -> some View {
        let selected = state.mascotStyle == style
        let open = style.isOpen(days: study.goalDays)
        return Button { state.mascotStyle = style } label: {
            VStack(spacing: 4) {
                Mascot(pose: .waving, size: 74)
                    .environment(\.mascotStyle, style)
                    .opacity(open ? 1 : 0.3)
                    .overlay {
                        if !open { Image(systemName: "lock.fill").font(.system(size: 22)) }
                    }
                Text(verbatim: style.name).font(.app(12, .medium))
                if !open, let rank = style.unlock {
                    Text("Låses upp vid \(rank.name), \(rank.days) dagar")
                        .font(.app(10)).foregroundStyle(Paint.muted)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 130)
            .background(selected ? Paint.inset : .clear, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(selected ? Paint.accentInk : .line, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .disabled(!open)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func themeButton(_ choice: ThemeChoice) -> some View {
        let selected = state.theme == choice
        let swatches = choice == .automatic
            ? [Theme.nysno.accent, Theme.polarnatt.strong]
            : [choice.theme(systemIsDark: false).strong, choice.theme(systemIsDark: false).accent]
        return Button { state.theme = choice } label: {
            HStack(spacing: 8) {
                HStack(spacing: -4) {
                    ForEach(swatches.indices, id: \.self) { index in
                        Circle().fill(swatches[index]).frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(.gray.opacity(0.4)))
                    }
                }
                Text(choice.name)
            }
            .font(.app(12, .medium))
            .padding(.horizontal, 15).frame(height: 38)
            .background(selected ? Paint.inset : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Paint.accentInk : .line, lineWidth: selected ? 2 : 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(13, .semibold))
                Text(detail).font(.app(11)).foregroundStyle(Paint.muted)
            }
            Spacer()
            control()
        }
        .padding(14)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 18))
    }

    private func toggle(_ label: LocalizedStringKey, _ isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn).labelsHidden().toggleStyle(.switch).tint(Paint.accentInk)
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
