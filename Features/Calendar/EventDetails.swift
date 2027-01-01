import SwiftUI

/// A click on an event shows the rest of what the calendar says about it.
private struct EventDetailsButton: ViewModifier {
    let event: EventItem
    @State private var shown = false

    func body(content: Content) -> some View {
        Button { shown = true } label: { content.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .help(event.title)
            .popover(isPresented: $shown) { EventDetails(event: event).inOwnWindow() }
    }
}

extension View {
    func opensDetails(of event: EventItem) -> some View { modifier(EventDetailsButton(event: event)) }
}

private struct EventDetails: View {
    let event: EventItem
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: event.title).font(.headline)
            Label {
                Text(verbatim: "\(Swedish.string(event.start, .dateTime.weekday(.wide).day().month(.wide))) · \(event.timeText)")
            } icon: {
                Image(systemName: "clock")
            }
            if !event.location.isEmpty {
                Label { Text(verbatim: event.location) } icon: { Image(systemName: "mappin.and.ellipse") }
            }
            if !event.calendarName.isEmpty {
                Label { Text(verbatim: event.calendarName) } icon: { Image(systemName: "calendar") }
            }
            if event.deadline != nil {
                Toggle("Inlämnad", isOn: Binding(get: { state.isHandedIn(event) }, set: { state.setHandedIn(event.id, $0) }))
            }
            if !event.notes.isEmpty {
                Divider()
                ScrollView {
                    // Plain text: a calendar can be someone else's, so nothing in it becomes a link by itself.
                    Text(verbatim: event.notes).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: min(220, CGFloat(event.notes.count / 40 + event.notes.count(where: \.isNewline) + 1) * 17))
            }
        }
        .font(.icon(12))
        .frame(width: 320, alignment: .leading)
        .padding(14)
    }
}
