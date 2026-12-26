import SwiftUI

enum MailFilter: CaseIterable {
    case inbox, unread, starred, school, archived

    var title: LocalizedStringKey {
        switch self {
        case .inbox: "Inkorg"
        case .unread: "Olästa"
        case .starred: "Stjärnmärkta"
        case .school: "Skola"
        case .archived: "Arkiv"
        }
    }

    func matches(_ mail: MailThread) -> Bool {
        switch self {
        case .inbox: !mail.archived
        case .unread: !mail.archived && mail.unread
        case .starred: !mail.archived && mail.starred
        case .school: !mail.archived && mail.school
        case .archived: mail.archived
        }
    }
}

struct InboxView: View {
    @Environment(AppState.self) private var state
    @Environment(\.accent) private var accent
    @State private var filter: MailFilter = .inbox
    @State private var query = ""
    @State private var selection: UUID?
    @State private var reply = ""

    var body: some View {
        let visible = state.mails.filter {
            filter.matches($0) && (query.isEmpty || "\($0.sender) \($0.subject)".localizedCaseInsensitiveContains(query))
        }
        let selected = state.mails.first { $0.id == selection } ?? visible.first
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: Text("Inkorg"), subtitle: Text("\(state.unreadCount) olästa")) {
                TextField("Sök i mejlen…", text: $query)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 16).frame(width: 280, height: 40)
                    .background(.white.opacity(0.5), in: Capsule())
            }
            HStack {
                CapsulePicker(options: MailFilter.allCases, selection: $filter) { Text($0.title) }
                Spacer()
                Text("\(visible.count) konversationer").font(.app(13, .medium)).foregroundStyle(Color.muted)
            }
            HStack(alignment: .top, spacing: 18) {
                Card(padding: 10) {
                    VStack(spacing: 4) {
                        ForEach(visible) { row($0, selected: $0.id == selected?.id) }
                    }
                }
                .frame(width: 430)
                .fixedSize(horizontal: false, vertical: true)
                .entrance(0)
                if let selected {
                    reader(selected).entrance(1)
                } else {
                    Card { Text("Inga mejl här").foregroundStyle(Color.muted) }
                }
            }
        }
    }

    private func row(_ mail: MailThread, selected: Bool) -> some View {
        Button {
            selection = mail.id
            reply = ""
            update(mail.id) { $0.unread = false }
        } label: {
            HStack(spacing: 10) {
                Circle().fill(mail.unread ? accent : .clear).frame(width: 7, height: 7)
                Avatar(name: mail.sender, fill: mail.school ? .ink : .gray)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(mail.sender).font(.app(13, .semibold))
                        Spacer()
                        Text(verbatim: Swedish.calendar.isDateInToday(mail.date) ? Swedish.time(mail.date)
                             : Swedish.string(mail.date, .dateTime.day().month(.abbreviated)))
                            .font(.app(11)).foregroundStyle(Color.muted)
                        Image(systemName: mail.starred ? "star.fill" : "star")
                            .font(.system(size: 10))
                            .foregroundStyle(mail.starred ? accent : .clear)
                    }
                    Text(mail.subject).font(.app(12, mail.unread ? .semibold : .regular)).lineLimit(1)
                    Text(mail.messages.last ?? "").font(.app(11)).foregroundStyle(Color.muted).lineLimit(1)
                }
            }
            .padding(12)
            .background(.white.opacity(selected ? 0.8 : 0), in: RoundedRectangle(cornerRadius: 20))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func reader(_ mail: MailThread) -> some View {
        Card(padding: 24) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(mail.subject).font(.app(22, .medium))
                    Spacer()
                    CircleButton(icon: mail.starred ? "star.fill" : "star", label: "Stjärnmärk", size: 36) {
                        update(mail.id) { $0.starred.toggle() }
                    }
                    CircleButton(icon: "envelope.badge", label: "Markera som oläst", size: 36) {
                        update(mail.id) { $0.unread = true }
                    }
                    CircleButton(icon: "archivebox", label: "Arkivera", size: 36) {
                        update(mail.id) { $0.archived.toggle() }
                        selection = nil
                    }
                }
                HStack(spacing: 8) {
                    Avatar(name: mail.sender, size: 28)
                    Text(mail.sender).font(.app(13)).foregroundStyle(Color.muted)
                }
                ForEach(mail.messages.indices, id: \.self) { index in
                    Text(mail.messages[index])
                        .font(.app(14))
                        .textSelection(.enabled)
                        .padding(18)
                        .background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 18))
                        .frame(maxWidth: 640, alignment: .leading)
                }
                Spacer(minLength: 30)
                composer(mail)
            }
        }
        .frame(minHeight: 540)
    }

    private func composer(_ mail: MailThread) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                // Reply texts are mail content, not UI, so they are Swedish literals.
                ForEach(["Tack!", "Det passar bra.", "Jag återkommer."], id: \.self) { chip in
                    Button { reply = chip } label: {
                        Text(verbatim: chip).font(.app(12, .medium))
                            .padding(.horizontal, 16).frame(height: 32)
                            .background(.white.opacity(0.65), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            TextEditor(text: $reply)
                .font(.app(13))
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(height: 92)
                .background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Svara")
            HStack {
                Text("⌘↩ för att skicka (demo, inget skickas)").font(.app(11)).foregroundStyle(Color.muted)
                Spacer()
                PillButton(title: "Skicka", icon: "paperplane", style: .dark) { send(mail) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(reply.isEmpty)
                    .opacity(reply.isEmpty ? 0.5 : 1)
            }
        }
        .padding(16)
        .background(.white.opacity(0.28), in: RoundedRectangle(cornerRadius: 24))
    }

    private func send(_ mail: MailThread) {
        guard !reply.isEmpty else { return }
        update(mail.id) { $0.messages.append(reply) }
        reply = ""
    }

    private func update(_ id: UUID, _ change: (inout MailThread) -> Void) {
        guard let index = state.mails.firstIndex(where: { $0.id == id }) else { return }
        change(&state.mails[index])
    }
}
