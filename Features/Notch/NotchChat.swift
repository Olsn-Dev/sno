import AppKit
import UniformTypeIdentifiers

/// A picture sent from the notch to the chat the student is in. The chat itself keeps what is said.
@MainActor @Observable
final class NotchChat {
    enum Step { case choose, preview, talk }

    /// The course whose chat it goes to.
    var course = ""
    /// Attached, and not yet sent. Nothing leaves the Mac before the student sends it.
    var pictures: [Data] = []
    var draft = ""
    var problem: String?
    /// The chat the message went to, and the first of the messages sent from here.
    private(set) var chat: String?
    private(set) var first: Int = 0

    var step: Step { chat != nil ? .talk : pictures.isEmpty ? .choose : .preview }

    /// What has been said since the notch was opened.
    func turns(in study: StudyStore?) -> [ChatTurn] {
        guard let chat, let turns = study?.chats[chat] else { return [] }
        return Array(turns.dropFirst(first))
    }

    func send(state: AppState, study: StudyStore) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = state.chatKey(for: course)
        guard !text.isEmpty || !pictures.isEmpty, !study.isWaiting(key) else { return }
        if chat != key {
            chat = key
            first = study.chats[key]?.count ?? 0
        }
        state.sendToChat(text, pictures: pictures, course: course, store: study)
        pictures = []
        draft = ""
        problem = nil
    }

    func add(_ found: [Data]) {
        problem = found.isEmpty && pictures.count < ChatPictures.limit ? String(localized: "Bilden kunde inte läsas.") : nil
        pictures = Array((pictures + found).prefix(ChatPictures.limit))
    }

    /// An answer under way still comes to the chat.
    func clear() {
        pictures = []
        draft = ""
        problem = nil
        chat = nil
        first = 0
    }
}

extension NotchModel {
    /// The chat of the sitting under way, or of the course last opened.
    func openChat() {
        let open = state.studySession?.courseKey ?? state.selectedCourse
        guard study != nil, let course = state.courses.first(where: { $0.id == open }) ?? state.courses.first else {
            mode = .message(String(localized: "Lägg till en kurs först, så har den en chatt."))
            return
        }
        chat.clear()
        chat.course = course.id
        mode = .chat
    }

    func sendChat() {
        guard let study else { return }
        chat.send(state: state, study: study)
    }

    func showChat() {
        state.selectedCourse = chat.course
        state.setStudyTool(.chat, for: chat.course)
        state.page = .courses
        close()
        openMain()
    }

    func pasteToChat() {
        Task { chat.add(await ChatPictures.read(.general, room: ChatPictures.limit - chat.pictures.count)) }
    }

    /// Snø comes forward while the file is picked, and then gives way to the app the student was in.
    func pickForChat() {
        guard !picking else { return }
        picking = true
        mode = .closed
        let before = NSWorkspace.shared.frontmostApplication
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .pdf]
        panel.allowsMultipleSelection = true
        NSApp.activate()
        panel.begin { [weak self] answer in
            let urls = answer == .OK ? panel.urls : []
            MainActor.assumeIsolated {
                guard let self else { return }
                if before != .current { before?.activate() }
                Task {
                    let found = await ChatPictures.read(urls, room: ChatPictures.limit - self.chat.pictures.count)
                    if !urls.isEmpty { self.chat.add(found) }
                    self.picking = false
                    self.mode = .chat
                }
            }
        }
    }
}
