import SwiftUI

struct SettingsView: View {
    private static let zoomLevels = [0.76, 0.80, 0.85, 0.92, 1.0]
    @Environment(AppState.self) private var state
    @State private var confirmReset = false

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Inställningar"), subtitle: Text("Färg, zoom, rörelse och data.")) { EmptyView() }
            HStack(alignment: .top, spacing: 18) {
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Accentfärg och zoom").font(.app(20, .medium))
                        HStack {
                            ForEach(Accent.allCases) { accent in
                                Button { state.accent = accent } label: {
                                    HStack(spacing: 7) {
                                        Circle().fill(accent.color).frame(width: 13, height: 13)
                                        Text(accent.name)
                                    }
                                    .font(.app(12, .medium))
                                    .padding(.horizontal, 15).frame(height: 38)
                                    .background(.white.opacity(state.accent == accent ? 0.9 : 0.4), in: Capsule())
                                    .overlay(Capsule().strokeBorder(state.accent == accent ? accent.color : .white, lineWidth: 1.5))
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(state.accent == accent ? .isSelected : [])
                            }
                        }
                        row("Zoom", "Mindre värde visar mer av tavlan") {
                            CapsulePicker(options: Self.zoomLevels, selection: $state.zoom) {
                                Text($0, format: .percent.precision(.fractionLength(0)))
                            }
                        }
                        row("Varmt glasskimmer", "Gyllene ljus över bakgrunden") { toggle("Varmt glasskimmer", $state.aura) }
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
                    }
                }
                .frame(width: 420)
            }
            .fixedSize(horizontal: false, vertical: true)
            .entrance(0)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Data").font(.app(20, .medium))
                    Text("\(state.courses.count) kurser · \(state.tasks.count) uppgifter · \(state.events.count) händelser · \(state.mails.count) mejl")
                        .font(.app(12)).foregroundStyle(Color.muted)
                    HStack {
                        PillButton(title: "Återställ demodata", icon: "arrow.counterclockwise") { confirmReset = true }
                        Text("Export kommer i milstolpe 6.").font(.app(12)).foregroundStyle(Color.muted)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .entrance(1)
        }
        .confirmationDialog("Återställ demodata? Dina egna kurser behålls.", isPresented: $confirmReset) {
            Button("Återställ", role: .destructive) { state.reset() }
        }
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(13, .semibold))
                Text(detail).font(.app(11)).foregroundStyle(Color.muted)
            }
            Spacer()
            control()
        }
        .padding(14)
        .background(.white.opacity(0.38), in: RoundedRectangle(cornerRadius: 18))
    }

    private func toggle(_ label: LocalizedStringKey, _ isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn).labelsHidden().toggleStyle(.switch).tint(.ink)
    }

    private func shortcut(_ keys: String, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            Text(verbatim: keys).font(.app(11, .bold))
                .frame(width: 60, height: 22)
                .background(Color.ink.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
            Text(title).font(.app(13))
            Spacer()
        }
        .padding(10)
        .background(.white.opacity(0.38), in: RoundedRectangle(cornerRadius: 14))
    }
}
