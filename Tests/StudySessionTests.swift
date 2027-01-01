import AppKit
import Testing
@testable import Sno

@MainActor struct StudySessionTests {
    let now = Swedish.calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12))!

    func page(_ number: Int, _ text: String) -> MaterialPage {
        MaterialPage(documentID: UUID(), title: "Book", number: number, text: text)
    }

    @Test func pageQuestions() {
        #expect(BookPages.asksWhere("Vilka sidor i boken kan jag hitta dessa på?"))
        #expect(BookPages.asksWhere("I vilka kapitel och på vilka sidor i boken hittar jag värmeväxlare?"))
        #expect(BookPages.asksWhere("Where in the book is buckling?"))
        #expect(!BookPages.asksWhere("Varför knäcker en pelare?"))
        #expect(!BookPages.namesBook("Vad är en bokföring?"))
    }

    @Test func theContentsPagesOfABook() {
        let contents = "Contents\n1 Introduction 1\n2 Heat conduction ..... 17\n2.1 Fourier's law 19\n3 Convection 63\n4 Heat exchangers 141\n5 Radiation 201"
        let text = "Heat flows from warm to cold.\nThe rate depends on the area.\nSee chapter 2 for more."
        let pages = [page(1, "Heat Transfer\nSecond edition"), page(5, contents), page(19, text), page(400, contents)]
        #expect(BookPages.contents(of: pages).map(\.number) == [5])
    }

    @Test func theTimerStartsOnceAndKeepsItsTime() {
        let state = AppState(store: .inMemory())
        state.startStudyTimer(.long, course: "a", now: now)
        #expect(state.focus.isRunning && state.focusMethod == .long && state.focusCourse == "a")
        // Another course takes over the running timer without restarting or pausing it.
        state.startStudyTimer(.pomodoro, course: "b", now: now.addingTimeInterval(120))
        #expect(state.focus.isRunning && state.focusMethod == .long && state.focusCourse == "b")
        #expect(state.focus.elapsed(at: now.addingTimeInterval(120)) == 120)
        state.pauseFocus(now: now.addingTimeInterval(120))
        // The next sitting starts from zero, also with the same method.
        state.startStudyTimer(.long, course: "b", now: now.addingTimeInterval(300))
        #expect(state.focus.elapsed(at: now.addingTimeInterval(300)) == 0)
    }

    @Test func yesterdaysSittingIsOver() {
        let state = AppState(store: .inMemory())
        state.beginStudy(TodayStudy(courseKey: "a", topics: ["Buckling"], isRehearsal: false), now: now)
        state.beginStudy(TodayStudy(courseKey: "a", topics: ["Beams"], isRehearsal: false), now: now.addingTimeInterval(86_400))
        #expect(state.studySession?.topics == ["Beams"])
        state.endStudy(now: now.addingTimeInterval(86_400))
        #expect(state.studySession == nil && !state.focus.isRunning)
    }

    @Test func questionsAboutNotesStayWithTheNotes() {
        #expect(!BookPages.asksWhere("Vilka sidor i mina anteckningar handlar om knäckning?"))
        #expect(!BookPages.asksWhere("Ge ett svar om boken"))
    }

    @Test func contentsAreFoundInARealPDFAndTheBookSteppedAsideOnlyForNotes() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func pdf(_ name: String, _ lines: [(String, String)]) throws -> URL {
            let url = folder.appending(path: "\(name).pdf")
            var box = CGRect(x: 0, y: 0, width: 400, height: 400)
            let drawing = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
            drawing.beginPDFPage(nil)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: drawing, flipped: false)
            for (row, line) in lines.enumerated() {
                let y = CGFloat(360 - row * 30)
                let font = [NSAttributedString.Key.font: NSFont.systemFont(ofSize: 12)]
                (line.0 as NSString).draw(at: CGPoint(x: 30, y: y), withAttributes: font)
                (line.1 as NSString).draw(at: CGPoint(x: 340, y: y), withAttributes: font)
            }
            NSGraphicsContext.current = nil
            drawing.endPDFPage()
            drawing.closePDF()
            return url
        }
        let store = try StudyStore(folder: folder.appending(path: "data", directoryHint: .isDirectory))
        let book = try pdf("Book", [("Introduction", "1"), ("Heat conduction", "17"), ("Fourier's law", "19"),
                                    ("Convection", "63"), ("Heat exchangers", "141"), ("Radiation", "201")])
        try await store.add(pdfAt: book, courseKey: "a", kind: .book)
        try await store.add(pdfAt: try pdf("Exam", [("Question 1", "")]), courseKey: "a", kind: .exam)
        let id = try #require(store.documents(for: "a").first { $0.kind == .book }?.id)
        let pages = store.pages(of: id).map { MaterialPage(documentID: id, title: "Book", number: 1, text: $0) }
        #expect(BookPages.contents(of: pages).count == 1)
        // With the exams set aside, the book is what is left to read.
        let exams = Set(store.documents(for: "a").filter { $0.kind == .exam }.map(\.id))
        #expect(store.materialPages(for: "a", excluding: exams).pages.map(\.title) == ["Book"])
        #expect(store.materialPages(for: "a").pages.map(\.title) == ["Exam"])
    }

    @Test func aSittingKeepsItsTopics() {
        let state = AppState(store: .inMemory())
        state.beginStudy(TodayStudy(courseKey: "a", topics: ["Buckling", "Torsion"], isRehearsal: false), now: now)
        #expect(state.page == .courses && state.selectedCourse == "a" && state.studySession?.topic == "Buckling")
        state.beginStudy(TodayStudy(courseKey: "a", topics: ["Beams"], isRehearsal: false), now: now)
        #expect(state.studySession?.topics == ["Buckling", "Torsion"])
        state.beginStudy(TodayStudy(courseKey: "b", topics: ["Beams"], isRehearsal: false), now: now)
        #expect(state.studySession?.courseKey == "b")
    }

    @Test func notesStayWithTheirCourseAndSteerThePlan() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        for _ in 0..<2 {
            store.saveNote("a", SessionNote(date: now, topics: ["Buckling"], feeling: .hard, text: "slenderness"))
        }
        #expect(store.study("a").sessions.count == 2 && store.study("b").sessions.isEmpty)
        #expect(try #require(Mastery.of("Buckling", in: store.study("a").events)) < 0.3)
        #expect(try StudyStore(folder: folder).study("a").sessions.first?.text == "slenderness")
    }

    @Test func savedStudyWithoutSittingsStillOpens() throws {
        #expect(try JSONDecoder().decode(CourseStudy.self, from: Data("{}".utf8)).sessions.isEmpty)
    }

    @Test func aMissedDayIsNoticedAndMovedOn() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        for _ in 0..<2 { store.saveNote("a", SessionNote(date: now.addingTimeInterval(-30 * 86_400), topics: ["Buckling"], feeling: .hard, text: "")) }
        let exam = now.addingTimeInterval(20 * 86_400)
        store.logPlan("a", exam: exam, now: now)
        let tomorrow = now.addingTimeInterval(86_400)
        #expect(store.missedDays("a", now: now).isEmpty)
        #expect(store.missedDays("a", now: tomorrow).count == 1)
        // Opening the plan again keeps yesterday as it was.
        store.logPlan("a", exam: exam, now: tomorrow)
        #expect(store.missedDays("a", now: tomorrow).map(\.topics) == [["Buckling"]])
        store.update("a") { $0.days[$0.days.firstIndex { !$0.done }!].topics = ["Torsion"] }
        let courses = [PlanTalk.Course(key: "a", name: "A", exam: exam)]
        #expect(!store.placeMissed("a", among: courses, automatic: false, now: tomorrow).isEmpty)
        #expect(store.missedDays("a", now: tomorrow).isEmpty)
        #expect(store.plan(for: "a", exam: exam, now: tomorrow).contains { $0.topics.contains("Torsion") })
        store.undoPlan("a")
        #expect(store.missedDays("a", now: tomorrow).map(\.topics) == [["Torsion"]])
    }

    @Test func missedLevelsGoToTheLightestDaysAndCanBePutBack() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        let exam = now.addingTimeInterval(20 * 86_400)
        for key in ["a", "b"] {
            store.update(key) { study in
                study.minutesPerDay = 45
                study.record(topic: "\(key)1", score: 0.5)
            }
        }
        let calendar = Swedish.calendar
        let yesterday = calendar.startOfDay(for: now)
        let today = calendar.date(byAdding: .day, value: 1, to: yesterday)!
        let free = calendar.date(byAdding: .day, value: 8, to: yesterday)!
        store.logPlan("a", exam: exam, now: now)
        // A level of its own, so that it is not on the coming days already.
        store.update("a") { $0.days[0].topics = ["Missad"] }
        // The other course leaves one day empty, which makes it the lightest.
        store.update("b") { study in
            study.plan.start = yesterday
            study.plan.fixed[free] = []
        }
        let courses = [PlanTalk.Course(key: "a", name: "A", exam: exam), .init(key: "b", name: "B", exam: exam)]
        store.placeAllMissed(courses, now: today)
        #expect(store.placements.map(\.date) == [free])
        #expect(store.missedDays("a", now: today).isEmpty)
        store.undoPlacements()
        #expect(store.missedDays("a", now: today).map(\.topics) == [["Missad"]])
        store.placeAllMissed(courses, now: today)
        #expect(store.placements.isEmpty)
    }

    @Test func aLevelMissedSeveralDaysIsPlacedOnceAndSoon() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        let exam = now.addingTimeInterval(40 * 86_400)
        for key in ["a", "b"] {
            store.update(key) { study in
                study.minutesPerDay = 45
                study.record(topic: "\(key)1", score: 0.5)
            }
        }
        let calendar = Swedish.calendar
        let first = calendar.startOfDay(for: now)
        func day(_ number: Int) -> Date { calendar.date(byAdding: .day, value: number, to: first)! }
        store.update("a") { $0.days = (0..<3).map { StudyDayLog(date: day($0), topics: ["Missad"]) } }
        // A much lighter day three weeks out is left alone.
        store.update("b") { $0.plan.fixed[day(24)] = [] }
        let courses = [PlanTalk.Course(key: "a", name: "A", exam: exam), .init(key: "b", name: "B", exam: exam)]
        let placed = store.placeMissed("a", among: courses, automatic: true, now: day(3))
        #expect(placed.count == 1)
        #expect(placed.allSatisfy { $0.date <= day(10) })
        #expect(store.study("a").plan.fixed.count == 1)
        #expect(store.missedDays("a", now: day(3)).isEmpty)
    }

    @Test func aDayWhoseLevelsWereClearedSinceIsNotMissed() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        store.update("a") {
            $0.days = [StudyDayLog(date: Swedish.calendar.startOfDay(for: now), topics: ["Klar"])]
            $0.passed["klar"] = now
        }
        #expect(store.missedDays("a", now: now.addingTimeInterval(86_400)).isEmpty)
    }

    @Test func endingTheDayKeepsWhatWasClearedAndMovesTheRest() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        let exam = now.addingTimeInterval(20 * 86_400)
        store.update("a") { study in
            study.minutesPerDay = 90
            for n in 1...6 { study.record(topic: "T\(n)", score: 0.5) }
        }
        store.logPlan("a", exam: exam, now: now)
        let planned = try #require(store.today("a", exam: exam, now: now)?.topics)
        #expect(planned.count == 2)
        store.update("a") {
            $0.passed[planned[0].lowercased()] = now
            $0.tested = now
        }
        let courses = [PlanTalk.Course(key: "a", name: "A", exam: exam)]
        #expect(store.canEndDay(courses, now: now))
        store.endDay(courses, now: now)
        #expect(store.doneTopics("a", now) == [planned[0]])
        #expect(store.placements.map(\.topic) == [planned[1]])
        #expect(store.placements.allSatisfy { $0.date > now })
        #expect(!store.canEndDay(courses, now: now))
        #expect(store.missedDays("a", now: now.addingTimeInterval(86_400)).isEmpty)
        store.undoPlacements()
        #expect(store.doneTopics("a", now) == nil)
        #expect(store.today("a", exam: exam, now: now)?.topics == planned)
    }

    @Test func endingADayWithNothingClearedStillNotesTheDay() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        let exam = now.addingTimeInterval(20 * 86_400)
        store.update("a") { study in
            study.minutesPerDay = 45
            for n in 1...3 { study.record(topic: "T\(n)", score: 0.5) }
        }
        let yesterday = Swedish.calendar.startOfDay(for: now.addingTimeInterval(-86_400))
        store.update("a") { $0.goals = [yesterday] }
        store.logPlan("a", exam: exam, now: now)
        store.endDay([.init(key: "a", name: "A", exam: exam)], now: now)
        store.logPlan("a", exam: exam, now: now)
        #expect(store.today("a", exam: exam, now: now) == nil)
        #expect(store.study("a").days.first { $0.date == Swedish.calendar.startOfDay(for: now) }?.auto == true)
        #expect(store.streak(["a"], now: now.addingTimeInterval(86_400)) == 1)
        #expect(store.missedDays("a", now: now.addingTimeInterval(86_400)).isEmpty)
    }

    @Test func whatCanBeTakenBackIsStillThereAfterARestart() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let exam = Date.now.addingTimeInterval(20 * 86_400)
        let courses = [PlanTalk.Course(key: "a", name: "A", exam: exam)]
        do {
            let store = try StudyStore(folder: folder)
            store.update("a") { study in
                study.minutesPerDay = 45
                for n in 1...3 { study.record(topic: "T\(n)", score: 0.5) }
            }
            store.logPlan("a", exam: exam)
            store.endDay(courses)
            #expect(!store.placements.isEmpty)
        }
        let again = try StudyStore(folder: folder)
        #expect(!again.placements.isEmpty)
        again.undoPlacements()
        #expect(again.today("a", exam: exam) != nil)
        #expect(try StudyStore(folder: folder).placements.isEmpty)
    }

    @Test func aDayMadeFreeIsNotMissed() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        for _ in 0..<2 { store.saveNote("a", SessionNote(date: now.addingTimeInterval(-30 * 86_400), topics: ["Buckling"], feeling: .hard, text: "")) }
        let exam = now.addingTimeInterval(20 * 86_400)
        store.logPlan("a", exam: exam, now: now)
        let tomorrow = Swedish.calendar.startOfDay(for: now.addingTimeInterval(86_400))
        var free = PlanAdjustments()
        free.restDates = [tomorrow]
        store.changePlan("a", to: free)
        store.logPlan("a", exam: exam, now: now)
        #expect(!store.missedDays("a", now: now.addingTimeInterval(2 * 86_400)).contains { $0.date == tomorrow })
    }

    @Test func aTickedDayKeepsWhatWasStudied() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        for topic in ["Buckling", "Torsion", "Beams", "Shear"] {
            for _ in 0..<2 {
                store.saveNote("a", SessionNote(date: now.addingTimeInterval(-30 * 86_400), topics: [topic], feeling: .hard, text: ""))
            }
        }
        let exam = now.addingTimeInterval(20 * 86_400)
        store.logPlan("a", exam: exam, now: now)
        let studied = try #require(store.today("a", exam: exam, now: now)).topics
        store.saveNote("a", SessionNote(date: now, topics: studied, feeling: .good, text: ""))
        let after = try #require(store.today("a", exam: exam, now: now))
        #expect(after.done && after.topics == studied)
    }

    @Test func aSavedSittingTicksTheDayOff() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        store.saveNote("a", SessionNote(date: now, topics: ["Buckling"], feeling: .good, text: ""))
        #expect(store.isDone("a", now) && !store.isDone("b", now))
        // The level was studied but not cleared, so it still gets a new day.
        #expect(store.missedDays("a", now: now.addingTimeInterval(86_400)).map(\.topics) == [["Buckling"]])
        store.setDone("a", now, false)
        #expect(!store.isDone("a", now))
    }

    @Test func theNextStepBeforeAnExam() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        for _ in 0..<2 {
            store.saveNote("a", SessionNote(date: now.addingTimeInterval(-30 * 86_400), topics: ["Buckling"], feeling: .hard, text: ""))
        }
        let exam = now.addingTimeInterval(20 * 86_400)
        let status = store.examStatus("a", exam: exam, now: now)
        #expect(status.daysLeft == 20 && status.topics == 1 && status.testedTopics == 1 && status.readiness < 0.3)
        guard case .today = store.nextSteps("a", exam: exam, now: now).first else { Issue.record("expected today's pass"); return }
        #expect(store.nextSteps("a", exam: exam, now: now).last == .practise("Buckling"))
        store.logPlan("a", exam: exam, now: now)
        // Today's pass stays on top, with the missed one as the next thing to do.
        #expect(store.nextSteps("a", exam: exam, now: now.addingTimeInterval(86_400)).dropFirst().first == .moveMissed(1))
    }

    @Test func aSittingOfAPlannedExamStaysBeforeTheExam() {
        let state = AppState(store: .inMemory())
        state.beginStudy(TodayStudy(courseKey: "a", topics: ["Buckling"], isRehearsal: false), now: now)
        #expect(state.studyTool(for: "a") == .chat)
    }

    @Test func aBookGivenAsText() {
        #expect(BookPages.typedNote(name: " ", contents: "") == nil)
        #expect(BookPages.typedNote(name: "Cengel", contents: "")?.contains("never give page") == true)
        #expect(BookPages.typedNote(name: "Cengel", contents: "4 Heat exchangers 141")?.contains("Heat exchangers 141") == true)
    }

    @Test func theToolsStayOnExamDayAndTickedDaysAreKept() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        for _ in 0..<2 {
            store.saveNote("a", SessionNote(date: now.addingTimeInterval(-10 * 86_400), topics: ["Buckling"], feeling: .hard, text: ""))
        }
        store.update("a") { $0.planReady = true }
        #expect(store.isPlanned("a", exam: now, now: now))
        #expect(!store.isPlanned("a", exam: now, now: now.addingTimeInterval(86_400)))
        store.logPlan("a", exam: now.addingTimeInterval(20 * 86_400), now: now)
        #expect(store.examStatus("a", exam: now.addingTimeInterval(20 * 86_400), now: now).doneDays == 1)
        // With only the rehearsal left there is nowhere to move a missed pass.
        #expect(store.moveTarget("a", exam: now, now: now) == nil)
    }
}
