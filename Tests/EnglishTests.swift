import Foundation
import Testing
@testable import Sno

/// English wishes and tasks are read by the same plain rules as the Swedish ones.
struct EnglishTests {
    let calendar = Swedish.calendar

    /// Saturday 26 December 2026, noon.
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12))! }

    func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test(arguments: ["CAD due Thursday", "CAD is due on Thursday", "CAD must be handed in Thursday"])
    func aHandInWithAWeekday(text: String) {
        let task = TaskText.read(text, now: now)
        #expect(task.title == String(localized: "Lämna in: \("CAD")"))
        #expect(task.due == day(2026, 12, 31))
        #expect(task.allDay)
    }

    @Test func datesAndTimes() {
        #expect(TaskText.read("Call the lab tomorrow at 2pm", now: now).due == day(2026, 12, 27, 14))
        #expect(TaskText.read("Read chapter 3 March 5th", now: now).due == day(2027, 3, 5))
        #expect(TaskText.read("Read chapter 4 on the 5th of March", now: now).title == "Read chapter 4")
        #expect(TaskText.read("Report in two weeks", now: now).due == day(2027, 1, 9))
        #expect(TaskText.read("Lab next week", now: now).due == day(2026, 12, 28))
        #expect(TaskText.read("Essay next Monday", now: now).due == day(2026, 12, 28))
    }

    @Test func aScannedListKeepsItsTitle() {
        let task = TaskText.read("Lab 1 due Jan 8 at 11:59pm", now: now, markHandIn: false)
        #expect(task.due == day(2027, 1, 8, 23, 59))
    }

    @Test func planWishes() {
        let read = { PlanText.read($0, topics: ["Buckling"], now: now) }
        #expect(read("Saturday off").commands == [.restDate(day(2026, 12, 26))])
        #expect(read("no studying on Fridays").commands == [.restWeekday(6)])
        #expect(read("move Tuesday to Thursday").commands == [.move(from: day(2026, 12, 29), to: day(2026, 12, 31))])
        #expect(read("more buckling").commands == [.focus(topic: "Buckling", more: true)])
        #expect(read("I missed yesterday").commands == [.restart])
        #expect(read("never on Sundays").commands.isEmpty)
    }

    @Test func kindsOfLessonsAndMail() {
        #expect(LessonKind.from("Seminar 2") == .seminar)
        #expect(LessonKind.from("Hand-in: report") == .handIn)
        #expect(!LessonKind.isExam("Exam review"))
    }

    @Test(arguments: ["(10 points)", "[10 pts]", "10 marks", "10p"])
    func pointsInAnEnglishExam(quote: String) {
        #expect(ExamAnalysis.states(10, in: quote))
    }

    @Test func englishCourseMaterial() {
        #expect(MaterialKind.guess(from: "Exam 2025 answer key.pdf") == .other)
        #expect(MaterialKind.guess(from: "Exam 2025.pdf") == .exam)
        #expect(MaterialKind.readsLikeExam("Final exam in Solid Mechanics"))
        #expect(!LessonKind.isExam("Mock exam"))
        #expect(LessonKind.isExam("Exam: Thermodynamics"))
        #expect(Assistant.asksAboutMail("Anything new in my inbox?"))
        #expect(Assistant.asksAboutMail("Any email from the teacher?"))
    }

    @Test func commonEnglishWordsDoNotPickPages() {
        let pages = [MaterialPage(documentID: UUID(), title: "t", number: 1, text: "what does the and how"),
                     MaterialPage(documentID: UUID(), title: "t", number: 2, text: "buckling")]
        #expect(Tutor.ranked(pages, for: "What does the buckling load depend on?").map(\.number) == [2])
    }
}
