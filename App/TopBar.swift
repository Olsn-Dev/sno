import SwiftUI

struct TopBar: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Mascot(size: 34)
                Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Snø")
                    .font(.app(19, .bold))
                if let release = state.update { UpdateButton(release: release) }
            }
            .padding(.leading, 12)
            .padding(.trailing, state.update == nil ? 20 : 12)
            .frame(height: 46)
            .background(Paint.surface.opacity(0.8), in: Capsule())
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach(Page.tabs, id: \.self, content: tab)
            }
            .padding(4)
            .background(Paint.surface.opacity(0.8), in: Capsule())
            .overlay(Capsule().strokeBorder(Paint.line))
            Spacer(minLength: 8)
            CircleButton(icon: "bubble.left.and.text.bubble.right", label: "Fråga Snø") { state.overlay = .clade }
            CircleButton(icon: "gearshape", label: "Inställningar", selected: state.page == .settings) { state.page = .settings }
            CircleButton(icon: "magnifyingglass", label: "Sök") { state.overlay = .search }
            CircleButton(icon: "bell", label: "Notiser", selected: state.page == .notifications) { state.page = .notifications }
                .overlay(alignment: .topTrailing) {
                    if state.hasUnseenNotices { Circle().fill(Paint.accent).frame(width: 9, height: 9).offset(x: -10, y: 10).allowsHitTesting(false) }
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
            .foregroundStyle(selected ? Paint.onStrong : .ink)
            .background(selected ? Paint.strong : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
