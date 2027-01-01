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

    @Test func theBarsFollowTheBeatWithoutStayingAtTheTop() {
        var spectrum = NotchSpectrum(rate: 48000)
        func tone(_ volume: Double) -> [Float] {
            (0..<NotchSpectrum.size).map { Float(volume * sin(2 * .pi * 1200 * Double($0) / 48000)) }
        }
        var heights: [Float] = []
        // Two beats a second, each dying away, for eight seconds.
        for step in 0..<400 {
            spectrum.take(tone(0.5 * exp(-Double(step % 25) / 6) + 0.05), seconds: 0.02)
            if step >= 200 { heights.append(spectrum.levels[3]) }
        }
        #expect(heights.max()! > 0.6 && heights.max()! < 0.98)
        #expect(heights.max()! - heights.min()! > 0.3 && heights.min()! < 0.4)
        #expect(spectrum.levels[0] < 0.1 && spectrum.levels[5] < 0.1)
        // A tone that just goes on settles low.
        for _ in 0..<500 { spectrum.take(tone(0.5), seconds: 0.02) }
        #expect(abs(spectrum.levels[3] - 0.33) < 0.05)
        for _ in 0..<150 { spectrum.take(tone(0), seconds: 0.02) }
        #expect(spectrum.levels.allSatisfy { $0 < 0.01 })
    }

    @Test func theBarsTakeTheColourOfTheCover() throws {
        func cover(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) throws -> CGImage {
            let context = try #require(CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
                                                 space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(red: r, green: g, blue: b, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
            return try #require(context.makeImage())
        }
        // Dark blue is lifted to show on black.
        let blue = try #require(NotchArtwork.tints(of: cover(0.05, 0.1, 0.4)).first)
        #expect(blue.hue > 0.55 && blue.hue < 0.72 && blue.brightness >= 0.9)
        #expect(NotchArtwork.tints(of: try cover(0.3, 0.3, 0.3)).first?.saturation == 0)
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

@MainActor struct NotchSwayTests {
    /// A minute of the bars' own motion, thirty pictures a second.
    @Test func theIdleMotionStaysInRangeMovesSmoothlyAndIsNotStuckHigh() {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let frames = (0..<1800).map { NotchBars.sway(at: start.addingTimeInterval(Double($0) / 30)) }
        for bar in 0..<NotchSpectrum.bars {
            let levels = frames.map { $0[bar] }
            #expect(levels.allSatisfy { $0 >= 0 && $0 <= 1 })
            #expect(zip(levels, levels.dropFirst()).allSatisfy { abs($0 - $1) < 0.45 })
            #expect(levels.reduce(0, +) / Float(levels.count) < 0.55)
            #expect(levels.max()! - levels.min()! > 0.35)
        }
    }
}
