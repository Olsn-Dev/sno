import AppKit
import Testing
@testable import Sno

@Suite struct CoachLogicTests {
    private var stockholm: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        return calendar
    }
    private func day(_ month: Int, _ day: Int, hour: Int = 12) -> Date {
        stockholm.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour))!
    }

    @Test func blocksKeepFormulasAndColonsInTheText() {
        let reply = "prat\n=== steg\nstatus: rätt\nDå gäller: $$\\frac{a}{b}$$\n=== sammanfattning\nandel: 0,5\nBra."
        let blocks = ReplyBlock.parse(reply, keys: ["status", "andel"])
        #expect(blocks.map(\.name) == ["steg", "sammanfattning"])
        #expect(blocks[0].fields["status"] == "rätt")
        #expect(blocks[0].body == "Då gäller: $$\\frac{a}{b}$$")
        #expect(blocks[1].number("andel") == 0.5)
    }

    @Test func pointsNeverExceedTheMaximum() throws {
        let reply = "=== läst\nx\n=== steg\nstatus: fel\nFel.\n=== sammanfattning\npoäng: 9\nområde: Energi\nText."
        let grading = try #require(Grader.grading(from: reply, task: "t", maxPoints: 2, usedAnswerKey: false))
        #expect(grading.points == 2)
        #expect(grading.steps.map(\.status) == [.wrong])
        #expect(grading.topic == "Energi")
        #expect(Grader.grading(from: "Tyvärr.", task: "t", maxPoints: 2, usedAnswerKey: false) == nil)
    }

    @Test func anUnreadableScoreIsNotZero() throws {
        let start = "=== steg\n\nstatus: fel.\nFel.\n=== sammanfattning\n"
        let unknown = try #require(Grader.grading(from: start + "andel: hälften\nText.", task: "t", maxPoints: nil, usedAnswerKey: false))
        #expect(unknown.score == nil)
        #expect(unknown.steps.first?.status == .wrong)
        let worded = try #require(Grader.grading(from: start + "poäng: 1,5 av 2\nText.", task: "t", maxPoints: 2, usedAnswerKey: false))
        #expect(worded.score == 0.75)
    }

    @Test func savedProgressWithMissingFieldsStillOpens() throws {
        let study = try JSONDecoder().decode(CourseStudy.self, from: Data(#"{"minutesPerDay": 45}"#.utf8))
        #expect(study.minutesPerDay == 45)
        #expect(study.cards.isEmpty)
    }

    @Test func theCalculatorComputesOrRefuses() {
        #expect(Calculator.value(of: "2 + 3 * 4") == 14)
        #expect(Calculator.value(of: "sqrt(16) / 2^2") == 1)
        #expect(Calculator.value(of: "-2^2") == -4)
        #expect(Calculator.value(of: "0,5 · pi") == Double.pi / 2)
        for broken in ["2+", "((1)", "system(1)", "1/0", "2 3 x", String(repeating: "(", count: 400), ""] {
            #expect(Calculator.value(of: broken) == nil, "\(broken)")
        }
    }

    @Test func aWrongFinalValueIsMarked() {
        let reply = "=== uppgift\nområde: A\npoäng: 2\nRäkna.\n=== lösning\nuttryck: 10*3\nvärde: 31\nSå."
            + "\n=== uppgift\nområde: A\npoäng: 1\nIgen.\n=== lösning\nuttryck: 10*3\nvärde: 30\nSå."
        #expect(Practice.tasks(from: reply).map(\.confirmed) == [false, true])
    }

    @Test func cardsMoveFurtherAwayWhenKnown() {
        var card = Flashcard(front: "f", back: "b", topic: "t", documentID: UUID(), page: 1, quote: "q", due: .now)
        let now = day(3, 27, hour: 23)
        card = card.reviewed(.good, on: now, calendar: stockholm)
        // Over the change to summer time, a day is still the next date.
        #expect(card.due == day(3, 28, hour: 0))
        card = card.reviewed(.good, on: now, calendar: stockholm)
        card = card.reviewed(.good, on: now, calendar: stockholm)
        #expect(card.interval == 8)
        let forgotten = card.reviewed(.again, on: now, calendar: stockholm)
        #expect(forgotten.interval == 0)
        // It waits behind cards that were already due.
        var study = CourseStudy()
        var other = card
        other.due = day(3, 27, hour: 8)
        study.cards = [forgotten, other]
        #expect(study.dueCards(at: now).first?.id == other.id)
    }

    @Test func masteryNeedsMoreThanOneAnswer() {
        let old = StudyEvent(topic: "A", score: 0, date: day(1, 1))
        #expect(Mastery.of("A", in: [old]) == nil)
        let mastery = Mastery.of("a", in: [old, StudyEvent(topic: "A", score: 1, date: day(1, 2))])
        #expect((mastery ?? 0) > 0.5)
    }

    @Test func thePlanEndsWithARehearsalAndFavoursWeakTopics() {
        let topics = [PlanTopic(name: "svag", weight: 8, mastery: 0.1), PlanTopic(name: "stark", weight: 8, mastery: 1)]
        let plan = StudyPlan.make(topics: topics, from: day(1, 1), exam: day(1, 11), minutesPerDay: 45, calendar: stockholm)
        #expect(plan.count == 10)
        #expect(plan.last?.isRehearsal == true)
        #expect(plan.last?.date == day(1, 10, hour: 0))
        #expect(plan.filter { $0.topics == ["svag"] }.count > plan.filter { $0.topics == ["stark"] }.count)
        #expect(StudyPlan.make(topics: topics, from: day(1, 2), exam: day(1, 1), minutesPerDay: 90).isEmpty)
    }

    @Test func photosAreTurnedUprightAndShrunk() throws {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).jpg")
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3200, pixelsHigh: 800,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0))
        let destination = try #require(CGImageDestinationCreateWithURL(file as CFURL, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(bitmap.cgImage),
                                   [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let data = try #require(SolutionImages.jpegs(from: file).first)
        let result = try #require(NSBitmapImageRep(data: data))
        #expect(result.pixelsWide == 400 && result.pixelsHigh == 1600)
    }
}

@MainActor @Suite struct CoachStoreTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    private let text = "Entalpin är konstant över en strypventil."

    private func store(replying reply: String) async throws -> StudyStore {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let pdf = folder.appending(path: "Anteckningar.pdf")
        var box = CGRect(x: 0, y: 0, width: 600, height: 400)
        let drawing = try #require(CGContext(pdf as CFURL, mediaBox: &box, nil))
        drawing.beginPDFPage(nil)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: drawing, flipped: false)
        (text as NSString).draw(at: CGPoint(x: 40, y: 200), withAttributes: [.font: NSFont.systemFont(ofSize: 16)])
        NSGraphicsContext.current = nil
        drawing.endPDFPage()
        drawing.closePDF()
        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        try await store.add(pdfAt: pdf, courseKey: "a")
        store.ask = { _, _, _ in reply }
        return store
    }

    @Test func onlyCardsWithARealQuoteAreSavedAndTheySurviveARestart() async throws {
        let card = "=== kort\nfråga: F\nsvar: S\nområde: Ventil\ndoc: 1\nsida: 1\ncitat: "
        let store = try await store(replying: card + "Entalpin är konstant\n" + card.replacingOccurrences(of: "F", with: "G") + "påhittat citat")
        await store.makeCards(courseKey: "a", topic: "", model: .sonnet)
        #expect(store.study("a").cards.map(\.front) == ["F"])
        store.review(courseKey: "a", card: store.study("a").cards[0].id, .good)

        let reopened = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        #expect(reopened.study("a").cards.count == 1)
        #expect(reopened.study("a").events.map(\.topic) == ["Ventil"])
        reopened.delete(try #require(reopened.documents.first).id)
        #expect(reopened.study("a").cards.isEmpty)
        reopened.deleteAll(courseKey: "a")
        #expect(reopened.study("a") == CourseStudy())
    }

    @Test func anOralAnswerIsJudgedAndTheNextQuestionAsked() async throws {
        let store = try await store(replying: "=== fråga\nVarför?")
        await store.startOral(courseKey: "a", topic: "Ventil", model: .sonnet)
        store.ask = { _, _, _ in "=== bedömning\nresultat: delvis\nNästan.\n=== fråga\nOch sen?" }
        await store.answerOral(courseKey: "a", answer: "Därför", model: .sonnet)
        let session = try #require(store.study("a").oral)
        #expect(session.turns.map(\.question) == ["Varför?", "Och sen?"])
        #expect(session.turns.first?.verdict == "delvis")
        #expect(store.study("a").events.map(\.score) == [0.5])
    }

    @Test func aReplyThatCannotBeConfirmedSavesNothing() async throws {
        let store = try await store(replying: "Hej!")
        await store.grade(courseKey: "a", task: "t", solution: "s", files: [], answerKey: nil, maxPoints: 2, model: .sonnet)
        await store.makeMap(courseKey: "a", model: .sonnet)
        await store.makePractice(courseKey: "a", count: 2, model: .sonnet)
        #expect(store.study("a") == CourseStudy())
        #expect(store.problem("a", "grade") != nil)
        #expect(store.problem("a", "map") != nil)
        #expect(!store.isBusy("a", "practice"))
    }

    @Test func nothingIsSentWhenTheAttachmentCannotBeRead() async throws {
        let store = try await store(replying: "x")
        store.ask = { _, _, _ in
            Issue.record("Claude was called")
            return ""
        }
        let broken = folder.appending(path: "foto.jpg")
        try Data("inte en bild".utf8).write(to: broken)
        await store.grade(courseKey: "a", task: "t", solution: "", files: [broken], answerKey: nil, maxPoints: 2, model: .sonnet)
        await store.makeCards(courseKey: "empty", topic: "", model: .sonnet)
        #expect(store.problem("a", "grade") != nil)
        #expect(store.problem("empty", "cards") != nil)
    }
}
