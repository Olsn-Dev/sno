import SwiftUI

struct NotificationsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Notiser")) { EmptyView() }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(state.courses) { course in
                        ForEach(course.announcements, id: \.self) { text in
                            HStack {
                                Label(text, systemImage: "megaphone")
                                Spacer()
                                Text(course.name).foregroundStyle(Paint.muted)
                            }
                            .font(.app(13))
                            .padding(14)
                            .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
                        }
                    }
                }
            }
            .entrance(0)
        }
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
