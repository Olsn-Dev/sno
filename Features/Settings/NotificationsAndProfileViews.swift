import SwiftUI

struct NotificationsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let notices = state.notices()
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Notiser"), subtitle: Text("Uppgifter, händelser och mejl som behöver dig.")) { EmptyView() }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    if notices.isEmpty { MascotEmpty(pose: .cheering, text: "Inget nytt just nu.", size: 110) }
                    ForEach(notices) { notice in
                        Button { state.page = notice.page } label: {
                            HStack {
                                if let badge = notice.badge {
                                    EmblemView(badge: badge, size: 28)
                                    Text(notice.title).lineLimit(1)
                                } else {
                                    Label(notice.title, systemImage: notice.icon).lineLimit(1)
                                }
                                Spacer()
                                Text(notice.detail).foregroundStyle(Paint.muted).lineLimit(1)
                            }
                            .font(.app(13))
                            .padding(14)
                            .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .entrance(0)
        }
        .onChange(of: notices.map(\.id), initial: true) { state.markNoticesSeen() }
    }
}

struct ProfileView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Profil")) { EmptyView() }
            Card {
                HStack(spacing: 16) {
                    Avatar(name: NSFullUserName(), size: 64)
                    VStack(alignment: .leading) {
                        Text(verbatim: NSFullUserName()).font(.app(24, .light))
                        Text("Uppsala universitet").font(.app(13)).foregroundStyle(Paint.muted)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .entrance(0)
            Card { MascotEmpty(pose: .welcoming, text: "Snø – din læringspartner", size: 150) }
                .fixedSize(horizontal: false, vertical: true)
                .entrance(1)
        }
    }
}
