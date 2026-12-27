import CoreGraphics
import Foundation
import Testing
@testable import Sno

struct NotchExtrasTests {
    @Test func aPlayerTellsWhatItPlays() {
        let info: [AnyHashable: Any] = ["Player State": "Playing", "Name": "Midnight City", "Artist": "M83"]
        let track = NotchMusic.track(from: info, player: .spotify)
        #expect(track == NotchMusic.Track(player: .spotify, title: "Midnight City", artist: "M83", playing: true))
        #expect(NotchMusic.track(from: ["Player State": "Paused", "Name": "A"], player: .music)?.playing == false)
        #expect(NotchMusic.track(from: ["Player State": "Stopped", "Name": "A"], player: .music) == nil)
        #expect(NotchMusic.track(from: [:], player: .music) == nil)
    }

    @Test func aSilentPlayerDoesNotHideTheOneThatPlays() {
        let spotify = NotchMusic.Track(player: .spotify, title: "A", artist: "", playing: true)
        let music = NotchMusic.Track(player: .music, title: "B", artist: "", playing: false)
        #expect(NotchMusic.shown(after: music, from: .music, before: spotify) == spotify)
        #expect(NotchMusic.shown(after: nil, from: .music, before: spotify) == spotify)
        #expect(NotchMusic.shown(after: nil, from: .spotify, before: spotify) == nil)
        #expect(NotchMusic.shown(after: music, from: .music, before: nil) == music)
    }

    @Test func onlyPdfFilesAreTaken() {
        let urls = [URL(filePath: "/a/Fö 7.PDF"), URL(filePath: "/a/bild.png"), URL(string: "https://x.se/a.pdf")!]
        #expect(NotchDrop.pdfs(in: urls) == [urls[0]])
    }

    @Test func theCardSureAndWrongComesBeforeTheOneThatWaitedLongest() {
        func card(_ front: String, due: TimeInterval, sure: Bool? = nil) -> NotchCard {
            var card = Flashcard(front: front, back: "", topic: "", due: Date(timeIntervalSince1970: due))
            card.sure = sure
            return NotchCard(courseKey: "a", courseName: "A", card: card)
        }
        #expect(NotchCard.first(of: [card("new", due: 200), card("old", due: 100)])?.card.front == "old")
        #expect(NotchCard.first(of: [card("old", due: 100), card("sure", due: 200, sure: true)])?.card.front == "sure")
        #expect(NotchCard.first(of: []) == nil)
    }

    @Test @MainActor func thePictureAndWhatWasSaidGoAlongEveryTime() {
        let blocks = NotchAsk.blocks(picture: Data([1]), turns: [.init(question: "Hur börjar jag?", answer: "Rita.")],
                                     question: "Klart")
        #expect(blocks.count == 2)
        guard case .jpeg = blocks[0], case .text(let text) = blocks[1] else {
            Issue.record("Wrong blocks")
            return
        }
        #expect(text.contains("Hur börjar jag?") && text.contains("Rita.") && text.hasSuffix("Student: Klart"))
        #expect(NotchAsk.system(persona: "X").contains("Never give the final answer"))
    }

    @Test @MainActor func nothingIsSentBeforeThereIsSomethingToSay() async {
        let ask = NotchAsk()
        ask.converse = { _, _, _ in "  Börja med att rita.  " }
        ask.send(model: .sonnet)
        #expect(!ask.started)
        ask.picture = Data([1])
        ask.send(model: .sonnet)
        #expect(ask.busy)
        while ask.busy { await Task.yield() }
        #expect(ask.turns.map(\.answer) == ["Börja med att rita."])
        // An empty follow-up is not a question.
        ask.send(model: .sonnet)
        #expect(!ask.busy)
        ask.clear()
        #expect(!ask.started && ask.picture == nil)
    }

    @Test @MainActor func aGradedCardIsPutOffAndTheNextOneComes() throws {
        // In memory, so that the course is not written to the app's own data.
        let state = AppState(store: .inMemory(), defaults: UserDefaults(suiteName: "notch-card-\(UUID())")!)
        state.addCourse(name: "Termodynamik", code: "TE1")
        let key = try #require(state.courses.last?.id)
        let study = try StudyStore(folder: FileManager.default.temporaryDirectory.appending(path: "notch-card-\(UUID())"))
        let past = Date.now.addingTimeInterval(-86_400)
        study.update(key) {
            $0.cards = [Flashcard(front: "A", back: "", topic: "", due: past),
                        Flashcard(front: "B", back: "", topic: "", due: past.addingTimeInterval(60))]
        }
        let model = NotchModel(state: state, study: study)
        model.nextCard()
        #expect(model.card?.card.front == "A" && model.mode == .card)
        model.revealCard()
        model.grade(.good)
        #expect(model.cardGraded)
        #expect(study.study(key).cards[0].due > .now)
        model.nextCard()
        #expect(model.card?.card.front == "B" && !model.cardShown)
    }

    @Test @MainActor func everyShapeFitsItsWindow() {
        let geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1512, height: 982), topInset: 32,
                                     leftArea: 663.5, rightArea: 663.5)
        let canvas = NotchView.canvas(geometry)
        let modes: [NotchMode] = [.closed, .menu, .reading, .tasks, .courses, .message(""), .typing, .card, .drop, .ask,
                                  .peek(Nudge(id: "", kind: .study, title: "", detail: ""))]
        for mode in modes {
            let size = NotchView.size(mode, geometry: geometry, rows: 20, ears: true, music: true, started: true)
            #expect(size.width <= canvas.width && size.height <= canvas.height - 20, "\(mode)")
        }
    }
}
