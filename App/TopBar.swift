import SwiftUI

struct TopBar: View {
    @Environment(AppState.self) private var state
    @Environment(\.accent) private var accent

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: "Snø")
                .font(.app(17, .semibold))
                .padding(.horizontal, 24)
                .frame(height: 46)
                .background(.white.opacity(0.4), in: Capsule())
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach(Page.tabs, id: \.self, content: tab)
            }
            .padding(4)
            .background(.white.opacity(0.5), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.7)))
            Spacer(minLength: 8)
            CircleButton(icon: "gearshape", label: "Inställningar", selected: state.page == .settings) { state.page = .settings }
            CircleButton(icon: "magnifyingglass", label: "Sök") { state.overlay = .search }
            CircleButton(icon: "bell", label: "Notiser", selected: state.page == .notifications) { state.page = .notifications }
                .overlay(alignment: .topTrailing) {
                    Circle().fill(accent).frame(width: 9, height: 9).offset(x: -10, y: 10).allowsHitTesting(false)
                }
            CircleButton(icon: "person", label: "Profil", selected: state.page == .profile) { state.page = .profile }
        }
    }

    private func tab(_ page: Page) -> some View {
        let selected = state.page == page
        return Button { state.page = page } label: {
            HStack(spacing: 7) {
                Text(page.title)
                if page == .inbox, state.unreadCount > 0 { Badge(count: state.unreadCount) }
                if page == .tasks, state.openTaskCount > 0 { Badge(count: state.openTaskCount) }
            }
            .font(.app(14, .medium))
            .padding(.horizontal, 17)
            .frame(height: 40)
            .foregroundStyle(selected ? Color.white : .ink)
            .background(selected ? Color.ink : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
