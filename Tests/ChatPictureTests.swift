import AppKit
import Foundation
import Synchronization
import Testing
@testable import Sno

@MainActor @Suite struct ChatPictureTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "chat-pictures-\(UUID())")
    private let one = Data([1]), two = Data([2])

    /// What was sent, call by call.
    private final class Sent: Sendable {
        let calls = Mutex<[(blocks: [ClaudeCLI.Block], system: String)]>([])
        func pictures(_ index: Int) -> [Data] {
            calls.withLock { $0[index].blocks }.compactMap { if case .jpeg(let data) = $0 { data } else { nil } }
        }
        func text(_ index: Int) -> String {
            calls.withLock { $0[index].blocks }.compactMap { if case .text(let text) = $0 { text } else { nil } }.joined(separator: "\n")
        }
    }

    private func store(_ sent: Sent, reply: String = "Bra början.\n===\n{\"ready\": false}") throws -> StudyStore {
        let store = try StudyStore(folder: folder)
        store.webSearchAllowed = { true }
        store.ask = { blocks, system, _ in
            sent.calls.withLock { $0.append((blocks, system)) }
            return reply
        }
        return store
    }

    private var saved: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Files").path)) ?? [])
            .filter { $0.hasPrefix(ChatPictures.prefix) }
    }

    @Test func theLatestPictureGoesAlongWithTheNextAnswersInTheGuide() async throws {
        let sent = Sent()
        let store = try store(sent)
        store.guides["a"] = GuideState(start: 0)
        func say(_ text: String, _ pictures: [Data] = []) async {
            await store.guide(text, courseKey: "a", model: .sonnet, resistance: .normal, topic: "Moment", pictures: pictures)
        }
        await say("Här är mitt försök", [one])
        await say("Plus?")
        await say("Nytt försök", [two])
        await say("Så?")
        #expect((0..<4).map(sent.pictures) == [[one], [one], [two], [two]])
        #expect(sent.text(1).contains("Här är mitt försök [bild bifogad]"))
        #expect(sent.text(0).contains("with this message") && sent.text(1).contains("earlier in the chat"))
        #expect(sent.calls.withLock { $0[0].system }.contains("Bilder från studenten"))
    }

    @Test func theGuideGoesOnWhereItWasSwitchedOff() async throws {
        let sent = Sent()
        let store = try store(sent)
        #expect(!store.resumeGuide("a"))
        await store.ask("Före guiden", courseKey: "a", model: .sonnet)
        await store.startGuide(courseKey: "a", model: .sonnet, resistance: .normal, topic: "Moment")
        await store.guide("Mitt första svar", courseKey: "a", model: .sonnet, resistance: .normal, topic: "Moment")
        store.guides["a"] = nil
        await store.ask("okej visst", courseKey: "a", model: .sonnet)
        #expect(store.resumeGuide("a") && store.chats["a"]?.count == 4)
        await store.guide("Och sen?", courseKey: "a", model: .sonnet, resistance: .normal, topic: "Moment")
        #expect(sent.text(4).contains("Mitt första svar") && sent.text(4).contains("okej visst"))
        #expect(!sent.text(4).contains("Före guiden"))
    }

    @Test func theNextLevelOpensGuidedAlsoWhenTheGuideWasOff() async throws {
        let store = try store(Sent())
        let state = AppState(store: .inMemory())
        let chat = StudySession.levelChat("a", "Moment")
        state.beginGuidedLevel("Moment", course: "a", store: store)
        // The chat itself starts a new level, so nothing is set beforehand.
        #expect(state.studySession?.isLevel == true && state.chatKey(for: "a") == chat && state.studyTool(for: "a") == .chat)
        #expect(store.guides[chat] == nil)
        await store.startGuide(courseKey: "a", model: .sonnet, resistance: .normal, topic: "Moment", chat: chat)
        store.guides[chat] = nil
        state.beginGuidedLevel("Moment", course: "a", store: store)
        #expect(store.guides[chat] == GuideState(start: 0) && store.chats[chat]?.count == 1)
    }

    @Test func aFailedMessageCanBeSentAgainWithItsPictures() async throws {
        let store = try store(Sent())
        store.ask = { _, _, _ in throw ClaudeCLI.Failure.noAnswer }
        await store.ask("Vad är det här?", courseKey: "a", model: .sonnet, pictures: [one])
        // The Mac is online here, so the network is not blamed.
        #expect(store.chats["a"]?.last?.error?.contains("Gränsen kan vara nådd") == true && saved.count == 1)
        #expect(store.takeBackFailed("a") == ChatDraft(text: "Vad är det här?", pictures: [one]))
        #expect(store.chats["a"]?.isEmpty == true && saved.isEmpty && store.takeBackFailed("a") == nil)
    }

    @Test func aPictureFromBeforeTheGuideIsNotSentAgain() async throws {
        let sent = Sent()
        let store = try store(sent)
        await store.ask("Vad är det här?", courseKey: "a", model: .sonnet, pictures: [one])
        await store.startGuide(courseKey: "a", model: .sonnet, resistance: .normal, topic: "Moment")
        #expect(sent.pictures(0) == [one] && sent.pictures(1).isEmpty)
    }

    @Test func anAnswerFromAPictureIsNotLookedUpOnTheWeb() async throws {
        let sent = Sent()
        let store = try store(sent, reply: "Det är en balk.\n===\n{\"found\": false, \"source\": \"general\", \"relevant\": true}")
        store.searchWeb = { _, _, _ in
            Issue.record("Searched the web")
            return WebAnswer(text: "", links: [])
        }
        await store.ask("Vad är det här?", courseKey: "a", model: .sonnet, pictures: [one])
        #expect(store.chats["a"]?.last?.answer?.source == .general)
        #expect(sent.text(0).contains("The student attached pictures"))
    }

    @Test func picturesOutliveARestartAndGoWithTheChat() async throws {
        let sent = Sent()
        let store = try store(sent)
        await store.ask("Vad är det här?", courseKey: "a", model: .sonnet, pictures: [one, two])
        #expect(saved.count == 2)
        // One that belongs to nothing is cleared away at the next start, and the others are kept.
        try one.write(to: try #require(store.pictureFile("chat-\(UUID()).jpg")))
        let again = try StudyStore(folder: folder)
        #expect(saved.count == 2)
        #expect(again.picturesToSend(again.chats["a"]?.last?.pictures ?? [], earlier: []) == [one, two])
        again.clearChat("a")
        #expect(saved.isEmpty)
    }

    @Test func aSavedChatCannotPointAtOtherFiles() throws {
        let store = try store(Sent())
        let files = folder.appending(path: "Files"), outside = folder.appending(path: "private.jpg")
        try two.write(to: outside)
        let inside = "chat-\(UUID())"
        try FileManager.default.createDirectory(at: files.appending(path: inside), withIntermediateDirectories: true)
        let link = "chat-\(UUID()).jpg"
        try FileManager.default.createSymbolicLink(at: files.appending(path: link), withDestinationURL: outside)
        let names = ["../private.jpg", "\(inside)/../../private.jpg", outside.path, link, "chat-.jpg", ""]
        for name in names { #expect(store.pictureFile(name) == nil, "\(name)") }
        #expect(store.picturesToSend(names, earlier: []).isEmpty)
        store.removePictures(names)
        #expect(try Data(contentsOf: outside) == two)
        let own = try store.savePictures([one])
        #expect(store.picturesToSend(own, earlier: []) == [one])
    }

    @Test func aChatSavedBeforePicturesStillOpens() throws {
        let old = try JSONDecoder().decode(ChatTurn.self, from: Data(#"{"question": "Hej"}"#.utf8))
        #expect(old.pictures.isEmpty && old.said == "Hej")
    }

    @Test func theBackupTakesThePicturesAlong() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "backup-pictures-\(UUID())")
        let files = root.appending(path: "Study/Files")
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        try one.write(to: files.appending(path: "chat-a.jpg"))
        let zip = root.appending(path: "copy.zip")
        let defaults = UserDefaults(suiteName: "backup-pictures-\(UUID())")!
        try Backup(folder: root).write(to: zip, defaults: defaults)
        let other = FileManager.default.temporaryDirectory.appending(path: "backup-pictures-\(UUID())")
        try Backup(folder: other).prepareRestore(from: zip)
        Backup(folder: other).applyPendingRestore(defaults: defaults)
        #expect(try Data(contentsOf: other.appending(path: "Study/Files/chat-a.jpg")) == one)
    }

    private func picture() throws -> Data {
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 30, bitsPerSample: 8,
                                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    @Test func theClipboardGivesAPictureButTextStaysText() async throws {
        let board = NSPasteboard(name: .init("sno-test-\(UUID())"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setData(try picture(), forType: .png)
        #expect(ChatPictures.wantsPaste(board))
        let found = await ChatPictures.read(board)
        let none = await ChatPictures.read(board, room: 0)
        #expect(found.count == 1 && none.isEmpty)
        board.setString("kopierad text", forType: .string)
        #expect(!ChatPictures.wantsPaste(board))
    }

    private func state() -> AppState {
        let state = AppState(store: .inMemory(), defaults: UserDefaults(suiteName: "chat-pictures-\(UUID())")!)
        state.addCourse(name: "Termodynamik", code: "TE1")
        return state
    }

    private func answered(_ store: StudyStore, _ chat: String) async {
        while store.chats[chat] == nil || store.isWaiting(chat) { await Task.yield() }
    }

    @Test func theNotchSendsToTheChatOfTheLevelUnderWay() async throws {
        let sent = Sent()
        let store = try store(sent), state = state()
        let course = try #require(state.courses.last?.id)
        state.beginLevel("Första huvudsatsen", course: course)
        let key = state.chatKey(for: course)
        #expect(key != course)
        let model = NotchModel(state: state, study: store)
        model.openChat()
        #expect(model.mode == .chat && model.chat.step == .choose && model.chat.course == course)
        model.sendChat()
        #expect(model.chat.step == .choose)
        model.chat.add([one])
        #expect(model.chat.step == .preview && store.chats[key] == nil)
        model.sendChat()
        #expect(model.chat.step == .talk && model.chat.pictures.isEmpty)
        await answered(store, key)
        // A new level is led by Snø from the first message.
        let turn = try #require(store.chats[key]?.last)
        #expect(turn.guided && turn.question == ChatPictures.unsaid && turn.pictures.count == 1)
        #expect(model.chat.turns(in: store) == [turn] && sent.pictures(0) == [one])
        // Closing forgets what the notch showed, and the chat keeps it.
        model.close()
        #expect(model.chat.step == .choose && store.chats[key]?.count == 1)
    }

    @Test func withoutASittingItGoesToTheCourseLastOpened() async throws {
        let sent = Sent()
        let store = try store(sent), state = state()
        let first = try #require(state.selectedCourse)
        state.addCourse(name: "Mekanik", code: "ME1")
        state.selectedCourse = first
        let model = NotchModel(state: state, study: store)
        model.openChat()
        #expect(model.chat.course == first)
        let other = try #require(state.courses.last?.id)
        model.chat.course = other
        model.chat.add([one])
        model.chat.draft = "Vad är det här?"
        model.sendChat()
        await answered(store, other)
        #expect(store.chats[first] == nil && store.chats[other]?.last?.question == "Vad är det här?")
        model.showChat()
        #expect(state.selectedCourse == other && state.studyTool(for: other) == .chat && model.mode == .closed)
    }
}
