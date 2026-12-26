import SwiftUI

struct IntegrationsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.accent) private var accent

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Integrationer"),
                       subtitle: Text("Demodata tills tjänsterna kopplas in i kommande milstolpar.")) { EmptyView() }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 3), spacing: 18) {
                ForEach(Array($state.services.enumerated()), id: \.element.id) { index, $service in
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
                        .foregroundStyle(item.enabled ? accent : .white)
                        .frame(width: 50, height: 50)
                        .background(Color.ink.opacity(item.enabled ? 1 : 0.3), in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.app(15, .semibold))
                        Text(item.subtitle).font(.app(12)).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 4)
                    Toggle(isOn: service.enabled) { Text(item.name) }.labelsHidden().toggleStyle(.switch).tint(.ink)
                }
                Label {
                    item.enabled ? Text(item.effect) : Text("Pausad. Inget synkas förrän du slår på den.")
                } icon: {
                    Image(systemName: item.enabled ? "checkmark" : "pause")
                }
                .font(.app(12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.white.opacity(0.4), in: RoundedRectangle(cornerRadius: 15))
                VStack(spacing: 6) {
                    HStack {
                        Text("Synkhälsa").foregroundStyle(Color.muted)
                        Spacer()
                        Text(item.health, format: .percent.precision(.fractionLength(0))).bold()
                    }
                    .font(.app(12))
                    ProgressView(value: item.health).tint(item.health > 0.9 ? .ink : accent)
                }
                Divider()
                HStack {
                    Text("Synkad \(Swedish.string(item.lastSynced, .dateTime.day().month(.abbreviated).hour().minute()))")
                        .font(.app(11)).foregroundStyle(Color.muted)
                    Spacer()
                    PillButton(title: "Synka nu") { service.wrappedValue.lastSynced = .now }
                        .disabled(!item.enabled)
                        .opacity(item.enabled ? 1 : 0.45)
                }
            }
        }
    }
}
