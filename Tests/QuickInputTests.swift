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
