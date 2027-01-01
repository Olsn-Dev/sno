import SwiftUI
import UniformTypeIdentifiers

/// Pictures the student sends with a message. They are made small, kept beside the course files and go with the
/// backup, and only their names are saved in the chat.
enum ChatPictures {
    static let limit = SolutionImages.limit
    static let prefix = "chat-"
    /// What a message says when only pictures were sent.
    static var unsaid: String { String(localized: "Titta på bilden.") }

    /// Photos and the pages of PDFs, ready to send.
    static func read(_ files: [URL], room: Int = limit) async -> [Data] {
        await Task.detached {
            var found: [Data] = []
            for file in files where found.count < room {
                found += SolutionImages.jpegs(from: file, maxPages: room - found.count)
            }
            return Array(found.prefix(max(0, room)))
        }.value
    }

    /// Copied files come first, since Finder may also put a picture of their icon there.
    @MainActor static func read(_ board: NSPasteboard, room: Int = limit) async -> [Data] {
        let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        if !files.isEmpty { return await read(files, room: room) }
        guard room > 0, let data = board.data(forType: .png) ?? board.data(forType: .tiff) else { return [] }
        return [SolutionImages.jpeg(of: data)].compactMap { $0 }
    }

    /// Whether ⌘V should attach something. Text is pasted as text, also when a picture of it came along.
    static func wantsPaste(_ board: NSPasteboard) -> Bool {
        if board.canReadObject(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier, UTType.pdf.identifier],
        ]) { return true }
        return board.string(forType: .string) == nil && board.availableType(from: [.png, .tiff]) != nil
    }

    static func blocks(_ pictures: [Data], new: Bool) -> [ClaudeCLI.Block] {
        guard !pictures.isEmpty else { return [] }
        return [.text(new ? "Pictures the student sent with this message:" : "Pictures the student sent earlier in the chat:")]
            + pictures.map { .jpeg($0) }
    }

    /// The text in the pictures, read on the Mac, so that the right pages of the material are found.
    static func words(in pictures: [Data]) async -> String {
        var lines: [String] = []
        for picture in pictures { lines += ((try? await CourseScan.lines(in: picture)) ?? []).map(\.text) }
        return String(lines.joined(separator: " ").prefix(1_000))
    }
}

extension ChatTurn {
    /// The question as it is told in later messages.
    var said: String { pictures.isEmpty ? question : question + " [bild bifogad]" }
}

extension StudyStore {
    /// Saves the pictures and returns their names. Nothing is left behind when one of them fails.
    func savePictures(_ pictures: [Data]) throws -> [String] {
        var names: [String] = []
        do {
            for picture in pictures {
                let name = "\(ChatPictures.prefix)\(UUID().uuidString).jpg"
                guard let file = pictureFile(name) else { throw CocoaError(.fileWriteInvalidFileName) }
                try picture.write(to: file, options: .atomic)
                names.append(name)
            }
        } catch {
            removePictures(names)
            throw error
        }
        return names
    }

    func removePictures(_ names: [String]) {
        for file in names.compactMap(pictureFile) { try? FileManager.default.removeItem(at: file) }
    }

    /// What goes along with a message: its own pictures, or else the latest ones, since the AI remembers nothing
    /// between two messages.
    func picturesToSend(_ names: [String], earlier: ArraySlice<ChatTurn>) -> [Data] {
        let names = names.isEmpty ? earlier.last(where: { !$0.pictures.isEmpty })?.pictures ?? [] : names
        return names.compactMap(pictureFile).compactMap { try? Data(contentsOf: $0) }
    }
}

extension AppState {
    /// The chat a course is in now: that of the sitting under way, or the course's own.
    func chatKey(for course: String) -> String {
        studySession.flatMap { $0.courseKey == course ? $0.chatKey : nil } ?? course
    }

    /// Sends a message to the chat a course is in, from the chat itself or from the notch.
    func sendToChat(_ text: String, pictures: [Data] = [], course: String, store: StudyStore) {
        let chat = chatKey(for: course)
        guard !store.isWaiting(chat) else { return }
        let session = studySession.flatMap { $0.courseKey == course ? $0 : nil }
        let text = text.isEmpty ? ChatPictures.unsaid : text
        studied(course)
        // A new level is always led by Snø, also when its first message comes from the notch.
        if session?.isLevel == true, store.guides[chat] == nil, (store.chats[chat] ?? []).isEmpty {
            store.guides[chat] = GuideState(start: 0)
        }
        let preferred = defaults.string(forKey: "cladeModel").flatMap(ClaudeModel.init) ?? .sonnet
        let model = ClaudeModel.forTask(.chat, preferred: preferred)
        if store.guides[chat] != nil {
            if let chosen = GuideState.command(in: text).resistance { defaults.set(chosen.rawValue, forKey: Resistance.key) }
            let resistance = defaults.string(forKey: Resistance.key).flatMap(Resistance.init) ?? .normal
            let topic = session?.topic ?? ""
            store.runChat(chat) {
                await store.guide(text, courseKey: course, model: model, resistance: resistance, topic: topic, chat: chat,
                                  pictures: pictures)
            }
        } else {
            let topics = session?.topics ?? []
            let name = courses.first { $0.id == course }?.name ?? ""
            store.runChat(chat) {
                await store.ask(text, courseKey: course, model: model, topics: topics, courseName: name, chat: chat,
                                pictures: pictures)
            }
        }
    }
}

/// Small pictures in a row. A click opens one, or takes it away while the message is being written.
struct PictureRow: View {
    let pictures: [Data]
    var size: CGFloat = 64
    var remove: ((Int) -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(pictures.enumerated()), id: \.offset) { index, data in
                if let image = NSImage(data: data) {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .accessibilityLabel("Bifogad bild")
                        .overlay(alignment: .topTrailing) {
                            if let remove {
                                Button { remove(index) } label: {
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white).frame(width: 18, height: 18)
                                        .background(.black.opacity(0.7), in: Circle())
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .padding(3)
                                .help("Ta bort bilden")
                                .accessibilityLabel("Ta bort bilden")
                            }
                        }
                }
            }
        }
    }
}

/// The pictures of a message that has been sent.
struct SentPictures: View {
    let names: [String]
    let store: StudyStore
    /// The height of each, or nil for the size they have in the chat.
    var height: CGFloat?
    @State private var images: [String: NSImage] = [:]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(names, id: \.self) { name in
                Button { if let file = store.pictureFile(name) { NSWorkspace.shared.open(file) } } label: {
                    if let image = images[name] {
                        Image(nsImage: image).resizable().scaledToFit()
                            .frame(maxWidth: height.map { $0 * 2 } ?? (names.count == 1 ? 260 : 110),
                                   maxHeight: height ?? (names.count == 1 ? 180 : 110))
                            .clipShape(RoundedRectangle(cornerRadius: height == nil ? 12 : 6))
                    } else {
                        RoundedRectangle(cornerRadius: 12).fill(Paint.inset).frame(width: height ?? 110, height: height ?? 80)
                            .overlay { Image(systemName: "photo").foregroundStyle(Paint.muted) }
                    }
                }
                .buttonStyle(.plain)
                .help("Öppna bilden")
                .accessibilityLabel("Bifogad bild")
            }
        }
        .task(id: names) {
            for name in names where images[name] == nil {
                images[name] = store.pictureFile(name).flatMap { try? Data(contentsOf: $0) }.flatMap { NSImage(data: $0) }
            }
        }
    }
}

/// ⌘V with a picture on the clipboard. A text field only takes text, so the key is caught before it.
struct PicturePaste: ViewModifier {
    let active: Bool
    var inNotch = false
    let paste: () -> Void
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onChange(of: active, initial: true) { _, on in on ? start() : stop() }
            .onDisappear(perform: stop)
    }

    private func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [inNotch, paste] event in
            let keys = event.modifierFlags.intersection([.command, .shift, .option, .control])
            guard keys == .command, event.charactersIgnoringModifiers == "v",
                  MainActor.assumeIsolated({ (event.window is NotchPanel) == inNotch && ChatPictures.wantsPaste(.general) }) else { return event }
            MainActor.assumeIsolated(paste)
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
