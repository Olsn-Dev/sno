import SwiftUI

/// The groups to the left, and the chosen one beside them.
struct SettingsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Inställningar"), subtitle: Text(state.settingsGroup.title)) { EmptyView() }
            HStack(alignment: .top, spacing: 18) {
                Card(padding: 14) {
                    VStack(spacing: 6) {
                        ForEach(SettingsGroup.allCases) { groupButton($0) }
                    }
                }
                .frame(width: 300)
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 18) { chosen }
                    .fixedSize(horizontal: false, vertical: true)
                    .id(state.settingsGroup)
            }
        }
    }

    @ViewBuilder private var chosen: some View {
        switch state.settingsGroup {
        case .look: LookCard()
        case .study:
            TeachingCard()
            CladeSettingsCard()
        case .reminders:
            RemindersCard()
            NotchSettingsCard()
        case .integrations: IntegrationsView()
        case .data:
            BackupCard()
            DataCard()
            HelpCard()
        }
    }

    private func groupButton(_ group: SettingsGroup) -> some View {
        let selected = state.settingsGroup == group
        return Button { state.settingsGroup = group } label: {
            HStack(spacing: 12) {
                Image(systemName: group.icon).font(.icon(16, .medium)).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.title).font(.app(14, .semibold))
                    Text(group.detail).font(.app(11)).opacity(0.8)
                }
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .frame(minHeight: 58)
            .foregroundStyle(selected ? Paint.onStrong : .ink)
            .background(selected ? Paint.strong : .clear, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct LookCard: View {
    @Environment(AppState.self) private var state
    @AppStorage(Hours.key) private var wholeHours = false
    @State private var language = AppLanguage.chosen() ?? AppLanguage.current

    var body: some View {
        @Bindable var state = state
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Tema och storlek").font(.app(20, .medium))
                HStack {
                    ForEach(ThemeChoice.allCases) { themeButton($0) }
                }
                SettingRow("Textstorlek", "Bara texten. Knappar och kort behåller sin storlek.") {
                    CapsulePicker(options: TextSize.allCases, selection: $state.textSize) { Text($0.name) }
                }
                SettingRow("Zoom", "Hela fönstret. Mindre värde visar mer av tavlan.") {
                    CapsulePicker(options: AppState.zoomLevels, selection: $state.zoom) {
                        Text($0, format: .percent.precision(.fractionLength(0)))
                    }
                }
                SettingRow("Språk", "Gäller efter att Snø har startats om") {
                    CapsulePicker(options: AppLanguage.allCases, selection: $language) { Text(verbatim: $0.name) }
                        .onChange(of: language) { AppLanguage.choose(language) }
                    if language != AppLanguage.current {
                        PillButton(title: "Starta om", style: .dark) { Installer.relaunch(Bundle.main.bundleURL) }
                    }
                }
                SettingRow("Kalenderns höjd", "Hela veckan i fönstret, eller större rader som du scrollar") {
                    CapsulePicker(options: CalendarHeight.allCases, selection: $state.calendarHeight) { Text($0.name) }
                }
                SettingRow("Avrunda timmar", "Visa 4 h i stället för 3,8 h", isOn: $wholeHours)
                SettingRow("Bakgrundsljus", "Sken och norrsken på himlen", isOn: $state.aura)
                SettingRow("Minska rörelse", "Hoppa över animationerna. Systeminställningen gäller alltid.", isOn: $state.reducedMotion)
            }
        }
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
}
