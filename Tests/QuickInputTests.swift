import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct QuickInputTests {
    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, year: Int = 2026) -> Date {
        Swedish.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// Saturday 26 December 2026.
    private var now: Date { date(12, 26, 14) }

    @Test(arguments: [
        ("Uppgift CAD ska in på torsdag", "Lämna in: CAD", 12, 31, 2026),
        ("Plugga kapitel 3 imorgon", "Plugga kapitel 3", 12, 27, 2026),
        ("Räkna tal i övermorgon", "Räkna tal", 12, 28, 2026),
        ("Labbrapport senast 14 januari", "Labbrapport", 1, 14, 2027),
        ("Boka rum den 3/1", "Boka rum", 1, 3, 2027),
        ("Ring mamma om två veckor", "Ring mamma", 1, 9, 2027),
        ("Handla nästa vecka", "Handla", 12, 28, 2026),
        ("Möte nästa måndag", "Möte", 12, 28, 2026),
        ("Städa på lördag", "Städa", 1, 2, 2027),
        ("Läs om fredagsmys", "Läs om fredagsmys", 12, 26, 2026),
        ("Uppgift 3 ska vara klar", "3", 12, 26, 2026),
    ])
    func sentencesBecomeTasks(text: String, title: String, month: Int, day: Int, year: Int) {
        let read = TaskText.read(text, now: now)
        #expect(read.title == title && read.due == date(month, day, year: year) && read.allDay)
    }

    @Test func aTimeAndACourseAreRead() {
        let course = Course(id: "c", name: "Energiteknik", code: "1FA333", progress: 0, assignments: [], announcements: [], grade: "–")
        let read = TaskText.read("Quiz Energiteknik fredag kl 15", now: now, courses: [course])
        #expect(read == TaskText(title: "Quiz Energiteknik", due: date(1, 1, 15, year: 2027), allDay: false, course: "c", dated: true))
    }

    @Test func tasksAreReadFromAListOfAssignments() {
        func line(_ text: String, _ y: Double, x: Double = 0.2) -> CourseScan.Line { CourseScan.Line(text: text, x: x, y: y) }
        let found = TaskScan.tasks(in: [
            line("Kommande uppgifter", 0.05), line("Inlämningsuppgift 1", 0.2),
            line("Förfallodatum 15 jan vid 23:59 | -/10 p", 0.23),
            line("Laborationsrapport", 0.3), line("Tillgänglig till 1 feb | Förfaller 20 jan. 17:00", 0.33),
            line("Quiz 2 - 3/12", 0.4), line("Konto", 0.5, x: 0.01),
        ], now: now)
        #expect(found.map(\.title) == ["Inlämningsuppgift 1", "Laborationsrapport", "Quiz 2"])
        #expect(found.map(\.due) == [Swedish.calendar.date(bySettingHour: 23, minute: 59, second: 0, of: date(1, 15, year: 2027))!,
                                     date(1, 20, 17, year: 2027), date(12, 3)])
        #expect(found.map(\.allDay) == [false, false, true])
    }

    @Test func coursesAreReadFromTheLinesOfACourseList() {
        func line(_ text: String, _ y: Double, x: Double = 0.2) -> CourseScan.Line { CourseScan.Line(text: text, x: x, y: y) }
        let found = CourseScan.courses(in: [
            line("Kurser", 0.05), line("Alla kurser", 0.1), line("Energiteknik 1FA333 13008 HT2026", 0.3),
            line("1FA333:13008:HT2026", 0.33), line("Termin: HT2026", 0.36), line("Konto", 0.38, x: 0.01),
            line("Högskoleingenjörsprogrammet i", 0.42), line("Maskinteknik", 0.46), line("TMA1Y:P1552:HT2025", 0.5),
            line("Produktutveckling och design", 0.57), line("I 1TE633 14663 HT2026", 0.61),
        ])
        #expect(found == [.init(name: "Energiteknik", code: "1FA333"),
                          .init(name: "Produktutveckling och design I", code: "1TE633")])
    }
}

@MainActor @Suite struct CourseTaskTests {
    @Test func aCourseShowsItsOwnTasksAndThoseFromAListNamedLikeIt() {
        let state = AppState()
        let course = Course(id: "c", name: "Energiteknik", code: "1FA333", progress: 0, assignments: [], announcements: [], grade: "–")
        state.tasks = [TaskItem(title: "a", course: "c"), TaskItem(title: "b", tag: "Energiteknik HT"),
                       TaskItem(title: "moved", tag: "Energiteknik", course: "other"), TaskItem(title: "none")]
        #expect(state.tasks(for: course).map(\.title).sorted() == ["a", "b"])
        state.setCourse("c", of: state.tasks[3].id)
        #expect(state.tasks(for: course).count == 3)
    }
}

@MainActor @Suite struct ScheduledExamTests {
    private func event(_ title: String, _ start: Date, notes: String = "") -> EventItem {
        EventItem(title: title, location: "", start: start, end: start.addingTimeInterval(3600), source: .timeEdit, notes: notes)
    }

    @Test func theNextExamOfTheCourseIsTaken() {
        let state = AppState()
        state.courses = [Course(id: "c", name: "Energiteknik", code: "1FA333", progress: 0, assignments: [], announcements: [], grade: "–")]
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func days(_ count: Double) -> Date { now.addingTimeInterval(count * 86_400) }
        state.events = [event("Tentamen Energiteknik", days(-3)), event("Övningstenta Energiteknik", days(2)),
                        event("Tentamen Mekanik", days(3)), event("Skriftlig tentamen", days(20), notes: "Kurs 1FA333"),
                        event("Omtentamen Energiteknik", days(90))]
        #expect(state.scheduledExam(for: "c", now: now)?.start == days(20))
        #expect(state.examDate(for: "c", chosen: nil, now: now) == days(20))
        #expect(state.examDate(for: "c", chosen: days(-10), now: now) == days(20))
        #expect(state.examDate(for: "c", chosen: days(5), now: now) == days(5))
    }
}

@MainActor @Suite struct ExamListTests {
    @Test func eachExamOfTheScheduleIsListedOnce() {
        let state = AppState()
        state.courses = [Course(id: "c", name: "Energiteknik", code: "1FA333", progress: 0, assignments: [], announcements: [], grade: "–")]
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func event(_ title: String, _ days: Double, _ source: EventSource) -> EventItem {
            let start = now.addingTimeInterval(days * 86_400)
            return EventItem(title: title, location: "", start: start, end: start.addingTimeInterval(3600), source: source)
        }
        state.events = [event("Tentamen Energiteknik", 30, .timeEdit), event("Energiteknik, Tentamen", 30, .timeEdit),
                        event("Tenta Modellering", 10, .appleCalendar)]
        let items = Overview.items(state: state, study: nil, now: now)
        #expect(items.filter { $0.kind == .exam }.map(\.title) == ["Tentamen Energiteknik"])
        let prompt = Assistant.prompt(question: "Vilka tentor har jag?", items: items, history: [], now: now)
        #expect(!prompt.contains("Modellering"))
        #expect(LessonKind.isExam("Tentamen") && !LessonKind.isExam("Examensarbete, handledning"))
    }

    @Test func aMailErrorIsToldByItsNumber() {
        #expect(MailError.from("execution error: x (-600)", timedOut: false) == .number(-600))
        #expect(MailError.from("(-1743)", timedOut: true) == .denied)
        #expect(MailError.from("", timedOut: true) == .silent)
    }
}

@Suite struct FocusAndSwipeTests {
    @Test func theTimerGoesThroughWorkAndBreaks() {
        let plan = FocusMethod.pomodoro.plan(own: .standardOwn)
        #expect(plan.phase(at: 0) == FocusPhase(number: 0, isWork: true, round: 1, length: 1500, left: 1500))
        #expect(!plan.phase(at: 1500).isWork && plan.phase(at: 1500).length == 300)
        // The fourth break is the long one, and then it starts over.
        #expect(plan.phase(at: 4 * 1500 + 3 * 300).length == 900)
        #expect(plan.phase(at: 4 * 1500 + 3 * 300 + 900 + 10) == FocusPhase(number: 8, isWork: true, round: 1, length: 1500, left: 1490))
    }

    @Test func aSwipeTurnsOneWeek() {
        var counter = SwipeCounter()
        #expect(counter.add(dx: -30, dy: 2, began: true) == nil)
        #expect(counter.add(dx: -30, dy: 2, began: false) == 1)
        #expect(counter.add(dx: -90, dy: 0, began: false) == nil)
        #expect(counter.add(dx: 80, dy: 0, began: true) == -1)
        #expect(counter.add(dx: 60, dy: 90, began: true) == nil)
    }
}

@Suite struct InstallerTests {
    @Test func onlyAnEmptyDownloadFolderIsRemoved() throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "sno-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        let other = folder.appending(path: "anteckningar.txt")
        try Data("a".utf8).write(to: other)
        Installer.removeIfEmpty(folder)
        #expect(files.fileExists(atPath: other.path))
        try files.removeItem(at: other)
        try Data().write(to: folder.appending(path: ".DS_Store"))
        Installer.removeIfEmpty(folder)
        #expect(!files.fileExists(atPath: folder.path))
    }

    @Test func onlyTheAnnouncedFileIsAccepted() {
        let data = Data("abc".utf8)
        #expect(Installer.matches(data, digest: "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
        #expect(!Installer.matches(data, digest: "sha256:00"))
        #expect(!Installer.matches(data, digest: nil))
    }

    @Test func aDamagedDownloadLeavesTheAppAlone() async throws {
        let folder = URL.temporaryDirectory.appending(path: "SnoInstall-\(UUID().uuidString)")
        let app = folder.appending(path: "Sno.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let zip = folder.appending(path: "x.zip")
        try Data("not the file".utf8).write(to: zip)
        let release = Release(version: "v9.0.0", notes: "", asset: "x.zip", digest: "sha256:00")
        await #expect(throws: Installer.Problem.damaged) {
            try await Installer.replace(app, with: zip, release: release, identifier: "dev.olsn.sno", current: "0.1.2")
        }
        #expect(FileManager.default.fileExists(atPath: app.path))
    }
}
