import CoreGraphics
import Foundation
import Testing
@testable import Sno

struct NudgeTests {
    /// Monday 4 January 2027.
    func at(_ hour: Int, _ minute: Int = 0, day: Int = 4) -> Date {
        Swedish.calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute))!
    }

    func facts(_ now: Date) -> NudgeRules.Facts {
        var facts = NudgeRules.Facts(now: now)
        facts.courses = [("a", "Termo"), ("b", "Regler")]
        facts.suggestion = ("a", "Termo", true)
        return facts
    }

    func lesson(_ start: Date) -> NudgeRules.Lesson {
        NudgeRules.Lesson(title: "Föreläsning", place: "Sal 1", start: start, end: start.addingTimeInterval(5400))
    }

    @Test func studyingIsSuggestedInTheAfternoonUntilALevelIsCleared() {
        #expect(NudgeRules.next(facts(at(14)), log: NudgeLog()) == nil)
        #expect(NudgeRules.next(facts(at(16)), log: NudgeLog())?.kind == .study)
        var done = facts(at(16))
        done.clearedToday = true
        #expect(NudgeRules.next(done, log: NudgeLog()) == nil)
    }

    @Test func quietAtNightDuringLessonsAndWhileAtWork() {
        #expect(NudgeRules.next(facts(at(23)), log: NudgeLog()) == nil)
        #expect(NudgeRules.next(facts(at(7)), log: NudgeLog()) == nil)
        var inClass = facts(at(16))
        inClass.lessons = [lesson(at(15, 15))]
        #expect(NudgeRules.next(inClass, log: NudgeLog()) == nil)
        var busy = facts(at(16))
        busy.studying = true
        #expect(NudgeRules.next(busy, log: NudgeLog()) == nil)
    }

    @Test func aLessonAboutToStartDoesNotWaitForItsTurn() {
        var facts = facts(at(10, 5))
        facts.lessons = [lesson(at(10, 15))]
        var log = NudgeLog()
        log.say(Nudge(id: "study", kind: .study, title: "", detail: ""), at: at(10))
        let nudge = NudgeRules.next(facts, log: log)
        #expect(nudge?.kind == .lecture)
        log.say(nudge!, at: facts.now)
        #expect(NudgeRules.next(facts, log: log) == nil)
    }

    @Test func theSameThingIsSaidOnceADayUnlessPutOff() {
        var log = NudgeLog()
        let nudge = NudgeRules.next(facts(at(16)), log: log)!
        log.say(nudge, at: at(16))
        #expect(NudgeRules.next(facts(at(18)), log: log) == nil)
        #expect(NudgeRules.next(facts(at(16, day: 5)), log: log)?.kind == .study)
        log.later(nudge, at: at(16))
        #expect(NudgeRules.next(facts(at(16, 30)), log: log) == nil)
        #expect(NudgeRules.next(facts(at(17, 1)), log: log)?.kind == .study)
    }

    @Test func notTodayTurnsDownStudyingButNotDeadlines() {
        var log = NudgeLog()
        log.notToday(at: at(15))
        #expect(NudgeRules.next(facts(at(16)), log: log) == nil)
        var due = facts(at(16))
        due.items = [OverviewItem(id: "t0", kind: .task, title: "Labb", date: at(23, 59))]
        #expect(NudgeRules.next(due, log: log)?.kind == .deadline)
        due.remindersOn = true
        #expect(NudgeRules.next(due, log: log) == nil)
    }

    @Test func puttingOffDoesNotSilenceLessons() {
        var log = NudgeLog()
        log.later(Nudge(id: "study", kind: .study, title: "", detail: ""), at: at(16))
        #expect(!log.isQuiet(at: at(16, 5)))
        var facts = facts(at(16, 5))
        facts.lessons = [lesson(at(16, 15))]
        #expect(NudgeRules.next(facts, log: log)?.kind == .lecture)
    }

    @Test func anExamOffersItsOwnCourseAndLeavesTheEveBeforeToTheReminder() {
        var facts = facts(at(12))
        facts.items = [OverviewItem(id: "x0", kind: .exam, title: "Tenta", detail: "Regler", date: at(9, day: 6))]
        #expect(NudgeRules.next(facts, log: NudgeLog())?.action == .study(course: "b"))
        facts.items[0] = OverviewItem(id: "x0", kind: .exam, title: "Tenta", detail: "Okänd", date: at(9, day: 6))
        #expect(NudgeRules.next(facts, log: NudgeLog())?.tellsOnly == true)
        facts.items[0] = OverviewItem(id: "x0", kind: .exam, title: "Tenta", detail: "Regler", date: at(9, day: 5))
        facts.remindersOn = true
        #expect(NudgeRules.next(facts, log: NudgeLog()) == nil)
    }

    @Test func nothingIsSuggestedWhenThePlanHasNothingLeft() {
        var facts = facts(at(16))
        facts.suggestion = nil
        #expect(NudgeRules.next(facts, log: NudgeLog()) == nil)
    }

    @Test func quietForTheDayEndsAtMidnight() {
        var log = NudgeLog()
        log.quietForTheDay(at: at(16))
        #expect(log.isQuiet(at: at(23, 59)))
        #expect(!log.isQuiet(at: at(0, 1, day: 5)))
    }

    @Test func aFullScreenWindowIsToldFromALargeOne() {
        let screen = CGSize(width: 1512, height: 982)
        #expect(NudgeRules.fillsScreen(CGRect(x: 0, y: 32, width: 1512, height: 950), screen: screen, topInset: 32))
        #expect(!NudgeRules.fillsScreen(CGRect(x: 0, y: 33, width: 1512, height: 949), screen: screen, topInset: 32))
        #expect(!NudgeRules.fillsScreen(CGRect(x: 36, y: 33, width: 1440, height: 913), screen: screen, topInset: 32))
    }
}
