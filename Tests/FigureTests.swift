import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct FigureTests {
    private let beam = #"{"kind":"beam","title":"Balk på två stöd","length":7,"unit":"m","supports":[{"at":0,"type":"pin","label":"A = ?"},{"at":7,"type":"roller"}],"loads":[{"type":"force","at":2,"label":"F = 10 kN"}]}"#

    @Test func anAnswerIsSplitAroundItsFigure() throws {
        let parts = AnswerPart.split("Så här ser det ut.\n<figure>\n\(beam)\n</figure>\nVilket stöd bär mest?\n$$F = ma$$")
        #expect(parts.count == 4)
        #expect(parts.first == .text("Så här ser det ut."))
        #expect(parts.last == .formula("F = ma"))
        guard case .figure(let figure) = parts[1] else { Issue.record("no figure"); return }
        #expect(figure.loads?.first?.label == "F = 10 kN")
    }

    @Test func aFigureThatCannotBeDrawnIsSaidSoAndNeverShownAsText() {
        for bad in ["{", #"{"kind":"photo","title":"x"}"#, beam.replacingOccurrences(of: "\"at\":2", with: "\"at\":9"),
                    beam.replacingOccurrences(of: "\"length\":7", with: "\"length\":0"),
                    #"{"kind":"graph","title":"x","curves":[{"points":[[0,0],[1]]}]}"#,
                    #"{"kind":"flow","title":"x","boxes":[{"id":"a","text":"A","col":0,"row":0}],"links":[{"from":"a","to":"b"}]}"#,
                    #"{"kind":"sketch","title":"x","shapes":[{"type":"circle","points":[[1,1]]}]}"#] {
            #expect(AnswerPart.split("Text <figure>\(bad)</figure>") == [.text("Text"), .brokenFigure])
        }
        // Cut off in the middle.
        #expect(AnswerPart.split("Text\n<figure>{\"kind\":") == [.text("Text"), .brokenFigure])
    }

    @Test func theAIGetsTheTitleBackAndNotTheDescription() {
        let said = Figure.described("Före <figure>\(beam)</figure> efter")
        #expect(said.contains("Balk på två stöd"))
        #expect(!said.contains("supports"))
        #expect(Figure.described("Utan figur") == "Utan figur")
    }

    @Test func rulesAreOnlySentWhenSomethingMayBeDrawn() {
        #expect(Figure.rules(for: "Vad är moment?", always: false) == nil)
        #expect(Figure.rules(for: "Vad är moment?", always: true) != nil)
        #expect(Figure.rules(for: Figure.request, always: false) != nil)
        #expect(Figure.isAsked(in: "Kan du skissa balken?"))
        #expect(!Figure.isAsked(in: "Vad betyder kriterium?"))
    }

    @Test func aFigureThatWasAskedForIsNotReplacedByAWebSearch() async throws {
        let store = try StudyStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
        final class Seen: @unchecked Sendable { var searched = false, system = "" }
        let seen = Seen()
        let beam = beam
        store.drawsFigures = { false }
        store.webSearchAllowed = { true }
        store.searchWeb = { _, _, _ in seen.searched = true; throw CancellationError() }
        store.ask = { _, rules, _ in
            seen.system = rules
            return "Här.\n<figure>\(beam)</figure>\n===\n{\"found\": false, \"citations\": [], \"source\": \"general\", \"relevant\": true}"
        }
        await store.ask("Rita det.", courseKey: "a", model: .sonnet)
        #expect(seen.system.contains("# Figures"))
        #expect(!seen.searched)
        #expect(Figure.isIn(store.chats["a"]?.last?.answer?.text ?? ""))
        await store.ask("Vad är det?", courseKey: "a", model: .sonnet)
        #expect(!seen.system.contains("# Figures"))
        #expect(seen.searched)
    }
}

@MainActor @Suite struct StudyWeekTests {
    private let now = Date.now
    private func day(_ offset: Int) -> Date {
        Swedish.calendar.date(byAdding: .day, value: offset, to: Swedish.calendar.startOfDay(for: now))!
    }

    private func store() throws -> StudyStore {
        let store = try StudyStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
        store.update("a") {
            for topic in ["A", "B", "C", "D", "E", "F"] { $0.record(topic: topic, score: 0) }
            $0.levels = ["A", "B", "C", "D", "E", "F"]
            $0.planReady = true
        }
        return store
    }

    @Test func comingDaysShowThePlanAndTheExam() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(6))
        for offset in 1...5 {
            let planned = try #require(store.plan(for: "a", exam: day(6)).first { $0.date == day(offset) })
            let items = store.studyItems(course, on: day(offset))
            #expect(items.filter { $0.kind == .level }.map(\.title) == (planned.isRehearsal ? [] : planned.topics))
            #expect(items.contains { $0.kind == .rehearsal } == planned.isRehearsal)
            #expect(items.allSatisfy { $0.status == .planned })
        }
        #expect(store.studyItems(course, on: day(6)).map(\.kind) == [.exam])
    }

    @Test func todayKeepsWhatIsClearedAndWhatIsLeft() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(6))
        store.logPlan("a", exam: day(6))
        let planned = try #require(store.today("a", exam: day(6))).topics
        store.update("a") {
            $0.tested = now
            $0.passed[planned[0].lowercased()] = now
        }
        let items = store.studyItems(course, on: now)
        #expect(items.filter { $0.status == .cleared }.map(\.title) == [planned[0]])
        #expect(Set(items.map(\.title)) == Set(planned))
    }

    @Test func earlierDaysShowWhatBecameOfThem() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(6))
        store.update("a") {
            $0.days = [StudyDayLog(date: day(-2), topics: ["A", "B"]), StudyDayLog(date: day(-1), topics: ["C"], movedTo: day(1))]
            $0.passed["a"] = day(-2).addingTimeInterval(3_600)
        }
        let items = store.studyItems(course, on: day(-2))
        #expect(items.map(\.title) == ["A", "B"])
        #expect(items.map(\.status) == [.cleared, .missed])
        #expect(store.studyItems(course, on: day(-1)).isEmpty)
        #expect(store.minutesLeft(items) == 0)
    }

    @Test func theWholePlanRunsFromTodayToTheExam() throws {
        let store = try store()
        let ahead = store.planAhead(PlanTalk.Course(key: "a", name: "Mekanik", exam: day(6)))
        #expect(ahead.first?.date == day(0))
        #expect(ahead.last?.date == day(6))
        #expect(ahead.last?.items.map(\.kind) == [.exam])
        #expect(ahead.contains { $0.items.contains { $0.kind == .rehearsal } })
        let planned = store.plan(for: "a", exam: day(6)).flatMap(\.topics)
        #expect(Set(ahead.flatMap(\.items).filter { $0.kind == .level }.map(\.title)) == Set(planned))
        #expect(store.planAhead(PlanTalk.Course(key: "a", name: "Mekanik", exam: nil)).isEmpty)
        #expect(store.planAhead(PlanTalk.Course(key: "a", name: "Mekanik", exam: day(-1))).isEmpty)
    }

    @Test func whatHasNoDayIsStillNamed() throws {
        let store = try store()
        store.update("a") { $0.passed["a"] = day(-2) }
        #expect(Set(store.levelsWithoutDay(PlanTalk.Course(key: "a", name: "Mekanik", exam: nil))) == ["B", "C", "D", "E", "F"])
        #expect(store.levelsWithoutDay(PlanTalk.Course(key: "a", name: "Mekanik", exam: day(12))).isEmpty)
        // A course that is over asks for nothing more.
        #expect(store.levelsWithoutDay(PlanTalk.Course(key: "a", name: "Mekanik", exam: day(-1))).isEmpty)
    }

    @Test func flashcardsStandOnTheDayTheyAreDue() throws {
        let store = try store()
        store.update("a") {
            $0.cards = [-5, 0, 2].map { Flashcard(front: "?", back: "!", topic: "A", due: day($0)) }
        }
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: nil)
        func cards(_ offset: Int) -> [String] { store.studyItems(course, on: day(offset)).filter { $0.kind == .cards }.map(\.title) }
        #expect(cards(0) == [String(localized: "Flashcards att repetera: \(2)")])
        #expect(cards(1).isEmpty)
        #expect(cards(2).count == 1)
        #expect(cards(-5).isEmpty)
    }

    @Test func levelsThereIsNoTimeForAreNamed() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(2))
        #expect(store.levelsWithoutDay(course).count == store.leftOut("a", exam: day(2)))
        #expect(!store.levelsWithoutDay(course).isEmpty)
    }

    /// Found by the student in 1.2.0: the calendar said that levels were cleared when only the day was ticked off.
    @Test func aTickedDayDoesNotClearItsLevels() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(12))
        store.update("a") {
            $0.passed["a"] = now
            $0.passed["d"] = day(-5)
            $0.days = [StudyDayLog(date: day(-1), topics: ["D", "E"], done: true),
                       StudyDayLog(date: day(0), topics: ["A", "B", "C"], done: true)]
        }
        let today = store.studyItems(course, on: day(0)).filter { $0.kind == .level }
        #expect(today.filter { $0.status == .cleared }.map(\.title) == ["A"])
        #expect(today.filter { $0.status == .planned }.map(\.title) == ["B", "C"])
        // The same as the overview on the dashboard says.
        let overview = store.todayLevels(try #require(store.today("a", exam: day(12))), exam: day(12))
        #expect(Set(overview.filter(\.cleared).map(\.topic)) == ["A"])
        #expect(overview.count == today.count)
        // The day before: the repetition is done, and the level that was not cleared is missed.
        let before = store.studyItems(course, on: day(-1))
        #expect(before.first { $0.title == "D" }?.status == .cleared)
        #expect(before.first { $0.title == "E" }?.status == .missed)
    }

    @Test func aMovedLevelLeavesTheRestAlone() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(9))
        let before = store.plan(for: "a", exam: day(9))
        let topic = try #require(before[1].topics.first)
        let move = try #require(store.moveLevel(topic, of: course, from: day(1), to: day(3)))
        let after = store.plan(for: "a", exam: day(9))
        #expect(!after[1].topics.contains(topic))
        #expect(after[3].topics.contains(topic))
        for index in before.indices where index != 1 && index != 3 { #expect(after[index] == before[index]) }

        #expect(store.canUndo(move))
        store.undo(move)
        #expect(store.plan(for: "a", exam: day(9)) == before)
        #expect(!store.canUndo(move))

        // Not to the rehearsal, the exam or a day that has been.
        let rehearsal = try #require(before.first { $0.isRehearsal }).date
        for date in [rehearsal, day(9), day(-1), day(1)] {
            #expect(store.moveLevel(topic, of: course, from: day(1), to: date) == nil)
        }
        #expect(store.plan(for: "a", exam: day(9)) == before)
    }

    @Test func aRepeatedLevelSurvivesAMove() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(12))
        store.update("a") {
            $0.passed["a"] = day(-3)
            $0.plan.start = day(0)
            $0.plan.fixed = [day(1): ["A", "B"], day(2): ["C"]]
            $0.plan.repeats = [day(1): ["A"]]
        }
        // What is left on the day is only a repetition, and the level that was moved does not come back to it.
        #expect(store.moveLevel("B", of: course, from: day(1), to: day(2)) != nil)
        #expect(store.plan(for: "a", exam: day(12))[1].topics == ["A"])
        #expect(store.plan(for: "a", exam: day(12))[2].topics == ["C", "B"])
        #expect(store.moveLevel("A", of: course, from: day(1), to: day(2)) != nil)
        #expect(store.plan(for: "a", exam: day(12))[1].topics.isEmpty)
        #expect(store.plan(for: "a", exam: day(12))[2].topics == ["C", "B", "A"])
    }

    @Test func aMissedLevelIsMovedByItself() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(12))
        store.update("a") { $0.days = [StudyDayLog(date: day(-1), topics: ["A", "B"])] }
        func missed() -> [String] { store.studyItems(course, on: day(-1)).filter { $0.status == .missed }.map(\.title) }
        #expect(missed() == ["A", "B"])
        _ = try #require(store.moveLevel("A", of: course, from: day(-1), to: day(2)))
        #expect(missed() == ["B"])
        let last = try #require(store.moveLevel("B", of: course, from: day(-1), to: day(2)))
        #expect(missed().isEmpty)
        #expect(store.missedDays("a").isEmpty)
        store.undo(last)
        #expect(missed() == ["B"])
    }

    @Test func todayCanBeMovedFrom() throws {
        let store = try store()
        let course = PlanTalk.Course(key: "a", name: "Mekanik", exam: day(9))
        let topic = try #require(store.today("a", exam: day(9))?.topics.first)
        _ = try #require(store.moveLevel(topic, of: course, from: day(0), to: day(4)))
        #expect(store.today("a", exam: day(9))?.topics.contains(topic) != true)
        #expect(store.studyItems(course, on: day(4)).contains { $0.title == topic })
    }

    @Test func choosingACourseLeavesTheStudyCalendar() {
        let state = AppState(store: .inMemory())
        state.showsStudyWeek = true
        state.selectedCourse = state.courses.first?.id
        #expect(!state.showsStudyWeek)
    }

    @Test func focusTimeIsAddedUpForEachDay() {
        var entries: [FocusEntry] = []
        entries.add(seconds: 600, course: "a", at: now)
        entries.add(seconds: 300, course: "b", at: now)
        #expect(entries.perDay([day(-1), day(0)]) == [0, 900])
    }
}

@Suite struct ChatMemoryTests {
    private let history = (1...60).map { (question: "fråga \($0).", answer: "svar \($0).") }

    @Test(arguments: ChatMemory.allCases) func asMuchAsChosenGoesAlong(memory: ChatMemory) {
        let count = memory.limit(guided: false)
        let prompt = Tutor.prompt(question: "nu", history: history, pages: [], documents: [], totalPages: 0, memory: count)
        #expect(prompt.components(separatedBy: "Earlier question:").count - 1 == count)
        #expect(prompt.contains("fråga \(61 - count).") && !prompt.contains("fråga \(60 - count)."))
        let guided = memory.limit(guided: true)
        let guide = Guide.prompt(message: "nu", history: history, pages: [], topic: "", memory: guided)
        #expect(guide.contains("fråga \(61 - guided).") && !guide.contains("fråga \(60 - guided)."))
    }

    @Test func theNorwegianRemembersMost() {
        for guided in [true, false] {
            let limits = [ChatMemory.danish, .swedish, .norwegian].map { $0.limit(guided: guided) }
            #expect(limits == limits.sorted() && Set(limits).count == 3)
        }
        // Whatever is remembered, the web gets no more than before.
        #expect(Tutor.webQuestion("nu", standalone: nil, earlier: history.map(\.question), pages: [])
            .components(separatedBy: "Earlier question:").count - 1 == 2)
    }
}

@Suite struct TextScaleTests {
    /// The window is drawn at 80 percent, and Apple's least size for text on a Mac is 10 points.
    @Test func noTextInTheWindowIsTooSmall() {
        for size in TextSize.allCases {
            let scale = TextScale(ground: .canvas, size: size)
            for points in 10...48 { #expect(scale.points(CGFloat(points)) * 0.8 >= 10) }
            #expect(scale.points(13) * 0.8 >= 12.8)
        }
    }

    @Test func largerStaysLarger() {
        for ground in [TextScale.Ground.canvas, .window, .fixed] {
            let sizes = (10...48).map { TextScale(ground: ground).points(CGFloat($0)) }
            #expect(sizes == sizes.sorted())
        }
        let sizes = TextSize.allCases.map { TextScale(ground: .canvas, size: $0).points(13) }
        #expect(sizes == sizes.sorted() && Set(sizes).count == 3)
    }

    /// The notch has no room to spare.
    @Test func theNotchIsLeftAsItWas() {
        #expect(TextScale().points(11) == 11)
        #expect(TextScale(size: .largest).points(11) == 11)
    }
}

@Suite struct MonthTitleTests {
    private func title(_ year: Int, _ month: Int, _ day: Int, short: Bool = false) -> String {
        let date = Swedish.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
        return Swedish.months(of: Swedish.week(of: date), short: short).lowercased()
    }

    @Test func aWeekInTwoMonthsNamesBoth() {
        #expect(title(2027, 1, 1) == "dec 2026 – jan 2027")
        #expect(title(2027, 1, 1, short: true) == "dec – jan")
        #expect(title(2027, 3, 31) == "mars – apr 2027" || title(2027, 3, 31) == "mar – apr 2027")
    }

    @Test func aWeekInOneMonthNamesIt() {
        #expect(title(2026, 12, 9) == "december 2026")
    }
}

@MainActor @Suite struct DeleteCourseTests {
    @Test func aSittingInTheCourseEndsWithIt() throws {
        let state = AppState(store: .inMemory())
        let course = try #require(state.courses.first), other = try #require(state.courses.last)
        func sit(in key: String) {
            state.studySession = StudySession(courseKey: key, topics: ["T"], isRehearsal: false, topic: "T", startedAt: .now)
            state.focusCourse = key
        }
        sit(in: other.id)
        state.deleteCourse(course.id)
        #expect(!state.courses.contains { $0.id == course.id })
        #expect(state.studySession?.courseKey == other.id && state.focusCourse == other.id)
        state.deleteCourse(other.id)
        #expect(state.studySession == nil && state.focusCourse == nil)
    }
}
