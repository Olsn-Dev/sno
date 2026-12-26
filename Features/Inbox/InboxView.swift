import SwiftUI

enum MailFilter: CaseIterable {
    case inbox, unread, starred, school, personal, ads, archived

    var title: LocalizedStringKey {
        switch self {
        case .inbox: "Inkorg"
        case .unread: "Olästa"
        case .starred: "Stjärnmärkta"
        case .school: "Skola"
        case .personal: "Privat"
        case .ads: "Reklam"
        case .archived: "Arkiv"
        }
    }

    func matches(_ mail: MailThread) -> Bool {
        if self == .archived { return mail.archived }
        if mail.archived || mail.isAd != (self == .ads) { return false }
        return switch self {
        case .inbox, .ads, .archived: true
        case .unread: mail.unread
        case .starred: mail.starred
        case .school: mail.school
        case .personal: !mail.school
        }
    }

    /// The calm view looks three weeks back, and only at what needs something.
    static func isCalm(_ mail: MailThread, now: Date = .now) -> Bool {
        mail.need != nil && !mail.archived && !mail.isAd && now.timeIntervalSince(mail.date) < 21 * 86400
    }
}

struct InboxView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openURL) private var openURL
    @State private var query = ""
    @State private var selection: UUID?
    @State private var reply = ""

    var body: some View {
        let visible = state.mails.filter {
            state.mailFilter.matches($0) && (!state.mailCalm || MailFilter.isCalm($0)) && (query.isEmpty || "\($0.sender) \($0.subject)".localizedCaseInsensitiveContains(query))
        }
        let selected = visible.first { $0.id == selection } ?? visible.first
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: Text("Inkorg"), subtitle: Text("\(state.unreadCount) olästa")) {
                if state.mailConnected {
                    PillButton(title: "Lugn", icon: "moon.zzz", style: state.mailCalm ? .dark : .light) {
                        state.mailCalm.toggle()
                        state.mailFilter = .inbox
                    }
                    PillButton(title: state.mailLoading ? "Hämtar …" : "Uppdatera", icon: "arrow.clockwise") {
                        Task { await state.refreshMail(asked: true) }
                    }
                }
                TextField("Sök i mejlen…", text: $query)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 16).frame(width: 280, height: 40)
                    .background(Paint.surface.opacity(0.5), in: Capsule())
            }
            HStack {
                // Archiving is not offered for real mail, which Snø only reads.
                CapsulePicker(options: MailFilter.allCases.filter {
                    state.mailConnected ? $0 != .archived && !(state.mailCalm && $0 == .ads) : $0 != .ads
                }, selection: Binding(get: { state.mailFilter }, set: { state.mailFilter = $0 })) { Text($0.title) }
                Spacer()
                Text("\(visible.count) konversationer").font(.app(13, .medium)).foregroundStyle(Paint.muted)
            }
            if state.mailConnected, let summary = state.mailSummary {
                Text(verbatim: summary).font(.app(11)).foregroundStyle(Paint.muted).textSelection(.enabled)
            }
            if state.mailConnected, state.unsortedMail > 0, state.mailSorting || state.mailCalm {
                Text("\(state.unsortedMail) mejl är inte genomgångna än").font(.app(11)).foregroundStyle(Paint.warning)
            }
            if state.mailCalm, !state.mailModel.isAvailable() {
                Text("Apple Intelligence är avstängt, så Lugn går bara på fasta ord och kan missa saker.")
                    .font(.app(11)).foregroundStyle(Paint.warning)
            }
            if let problem = state.mailProblem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
            }
            HStack(alignment: .top, spacing: 18) {
                Card(padding: 10) {
                    LazyVStack(spacing: 4) {
                        ForEach(visible) { row($0, selected: $0.id == selected?.id) }
                    }
                }
                .frame(width: 430)
                .fixedSize(horizontal: false, vertical: true)
                .entrance(0)
                if let selected {
                    reader(selected).entrance(1)
                } else {
                    Card {
                        if state.isLive, !state.mailConnected {
                            MascotEmpty(pose: .welcoming, text: "Koppla Mail under Inställningar, Integrationer.", size: 100)
                        } else if !state.mailCalm {
                            MascotEmpty(pose: .calm, text: "Inga mejl här", size: 100)
                        } else if state.unsortedMail > 0 {
                            MascotEmpty(pose: .thinking, text: "Jag är inte klar än", size: 100)
                        } else {
                            MascotEmpty(pose: .sleeping, text: "Inget som behöver dig", size: 100)
                        }
                    }
                }
            }
        }
        .task(id: selected?.id) {
            if let id = selected?.id { await state.loadBody(of: id) }
        }
    }

    private func row(_ mail: MailThread, selected: Bool) -> some View {
        Button {
            selection = mail.id
            reply = ""
            if mail.source == nil { update(mail.id) { $0.unread = false } }
        } label: {
            HStack(spacing: 10) {
                Circle().fill(mail.unread ? Paint.accentInk : .clear).frame(width: 7, height: 7)
                Avatar(name: mail.sender, fill: mail.school ? .strong : .strong.opacity(0.55))
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(mail.sender).font(.app(13, .semibold))
                        Spacer()
                        Text(verbatim: Swedish.calendar.isDateInToday(mail.date) ? Swedish.time(mail.date)
                             : Swedish.string(mail.date, .dateTime.day().month(.abbreviated)))
                            .font(.app(11)).foregroundStyle(Paint.muted)
                        Image(systemName: mail.starred ? "star.fill" : "star")
                            .font(.system(size: 10))
                            .foregroundStyle(mail.starred ? Paint.accentInk : .clear)
                    }
                    Text(mail.subject).font(.app(12, mail.unread ? .semibold : .regular)).lineLimit(1)
                    Text(verbatim: (state.mailCalm ? mail.need?.title : nil) ?? mail.source?.account ?? mail.messages.last ?? "").font(.app(11)).foregroundStyle(Paint.muted).lineLimit(1)
                }
            }
            .padding(12)
            .background(selected ? Paint.inset : .clear, in: RoundedRectangle(cornerRadius: 20))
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
                    if let source = mail.source {
                        if mail.isAd {
                            PillButton(title: "Inte reklam") { state.markNotAd(mail) }
                        } else if state.mailCalm {
                            PillButton(title: "Behöver inget", icon: "checkmark") { state.markHandled(mail) }
                        }
                        if let url = MailClient.link(messageID: source.messageId) {
                            PillButton(title: "Öppna i Mail", icon: "envelope", style: .dark) { openURL(url) }
                        }
                    } else {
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
                }
                HStack(spacing: 8) {
                    Avatar(name: mail.sender, size: 28)
                    Text(mail.sender).font(.app(13)).foregroundStyle(Paint.muted)
                }
                ForEach(mail.messages.indices, id: \.self) { index in
                    Text(mail.messages[index])
                        .font(.app(14))
                        .textSelection(.enabled)
                        .padding(18)
                        .background(Paint.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 18))
                        .frame(maxWidth: 640, alignment: .leading)
                }
                Spacer(minLength: 30)
                if mail.source == nil { composer(mail) }
            }
        }
        .frame(minHeight: 540)
    }

    private func composer(_ mail: MailThread) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                // Reply texts are mail content, written in the language the app runs in.
                ForEach([String(localized: "Tack!"), String(localized: "Det passar bra."), String(localized: "Jag återkommer.")], id: \.self) { chip in
                    Button { reply = chip } label: {
                        Text(verbatim: chip).font(.app(12, .medium))
                            .padding(.horizontal, 16).frame(height: 32)
                            .background(Paint.surface.opacity(0.65), in: Capsule())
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
                .background(Paint.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Svara")
            HStack {
                Text("⌘↩ för att skicka (demo, inget skickas)").font(.app(11)).foregroundStyle(Paint.muted)
                Spacer()
                PillButton(title: "Skicka", icon: "paperplane", style: .dark) { send(mail) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(reply.isEmpty)
                    .opacity(reply.isEmpty ? 0.5 : 1)
            }
        }
        .padding(16)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 24))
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
