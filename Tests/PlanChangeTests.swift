import Foundation
import Testing
@testable import Sno

@Suite struct PlanChangeTests {
    private let calendar = Swedish.calendar
    private let topics = [PlanTopic(name: "Böjning", weight: 3, mastery: nil), PlanTopic(name: "Vridning", weight: 2, mastery: nil),
                          PlanTopic(name: "Knäckning och stabilitet", weight: 1, mastery: nil)]
    private var names: [String] { topics.map(\.name) }

    /// January 2027: the 4th is a Monday.
    private func day(_ number: Int) -> Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: number))! }

    private func plan(_ adjustments: PlanAdjustments = PlanAdjustments(), now: Int = 4) -> [PlanDay] {
        StudyPlan.make(topics: topics, from: day(now), exam: day(14), minutesPerDay: 45, adjustments: adjustments, calendar: calendar)
    }

    private func change(_ text: String) -> PlanAdjustments? {
        let reading = PlanText.read(text, topics: names, now: day(4), calendar: calendar)
        #expect(reading.unknown.isEmpty)
        return PlanAdjustments().applying(reading.commands, now: day(4), calendar: calendar) { plan($0) }
    }

    @Test func theUsualWishesAreRead() {
        func read(_ text: String) -> [PlanCommand] { PlanText.read(text, topics: names, now: day(4), calendar: calendar).commands }
        #expect(read("Inget plugg på lördagar och söndagar") == [.restWeekday(7), .restWeekday(1)])
        #expect(read("jag är ledig i morgon") == [.restDate(day(5))])
        #expect(read("flytta tisdagens pass till torsdag") == [.move(from: day(5), to: day(7))])
        #expect(read("mer tid på knäckning och stabilitet") == [.focus(topic: "Knäckning och stabilitet", more: true)])
        #expect(read("mindre böjning") == [.focus(topic: "Böjning", more: false)])
        #expect(read("plugga på fredagar igen") == [.studyWeekday(6)])
        #expect(read("jag har missat en vecka") == [.restart])
    }

    @Test func whatIsNotUnderstoodIsToldAndNothingChanges() {
        for text in ["ta bort mina uppgifter", "gör det roligare", "xyz", "mer tid på något annat"] {
            let reading = PlanText.read(text, topics: names, now: day(4), calendar: calendar)
            #expect(reading.commands.isEmpty, "\(text)")
            #expect(!reading.unknown.isEmpty)
        }
    }

    @Test func aMoveChangesOnlyTheTwoDays() throws {
        let before = plan()
        let changed = plan(try #require(change("flytta tisdag till torsdag")))
        let different = zip(before, changed).filter { $0 != $1 }.map(\.1.date)
        #expect(different.allSatisfy([day(5), day(7)].contains))
        #expect(changed.first { $0.date == day(5) }?.topics.isEmpty == true)
        // The same topic is not put on a day twice.
        let moved = try #require(before.first { $0.date == day(5) }?.topics)
        let there = try #require(before.first { $0.date == day(7) }?.topics)
        #expect(changed.first { $0.date == day(7) }?.topics == there + moved.filter { !there.contains($0) })
    }

    @Test func aMovedFromDayThatIsAlsoFreeSaysSo() throws {
        let days = plan(try #require(change("flytta tisdag till torsdag och inget plugg på tisdagar")))
        #expect(days.first { $0.date == day(5) }?.isRest == true)
    }

    @Test func aWeekdayFreedAfterAMoveIsFree() throws {
        let moved = try #require(change("flytta tisdag till fredag"))
        let both = try #require(moved.applying([.restWeekday(6)], now: day(4), calendar: calendar) { plan($0) })
        #expect(plan(both).first { $0.date == day(8) }?.isRest == true)
    }

    @Test func aNoIsNeverReadAsAYes() {
        func read(_ text: String) -> PlanText.Reading { PlanText.read(text, topics: names, now: day(4), calendar: calendar) }
        #expect(read("plugga inte på fredagar").commands == [.restWeekday(6)])
        #expect(read("sluta plugga på fredagar").commands == [.restWeekday(6)])
        #expect(read("jag vill aldrig plugga på fredagar").commands.isEmpty)
    }

    /// What is not set by hand is shared out again each day, so that nothing falls behind the calendar.
    @Test func whatWasSetStaysFromOneDayToTheNext() throws {
        let adjusted = try #require(change("flytta torsdag till fredag och inget plugg på lördagar"))
        let later = plan(adjusted, now: 6)
        #expect(later.first { $0.date == day(8) }?.topics == plan(adjusted).first { $0.date == day(8) }?.topics)
        #expect(later.first { $0.date == day(7) }?.topics.isEmpty == true)
        #expect(later.first { $0.date == day(9) }?.isRest == true)
    }

    @Test func aFreeLastDayMovesTheRehearsal() throws {
        let days = plan(try #require(change("inget plugg på onsdagar")))
        #expect(days.filter(\.isRest).map(\.date) == [day(6), day(13)])
        #expect(days.first(where: \.isRehearsal)?.date == day(12))
    }

    @MainActor @Test func changesAreSavedAndCanBeUndone() throws {
        let folder = URL.temporaryDirectory.appending(path: "SnoPlan-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try StudyStore(folder: folder)
        let adjusted = try #require(change("ledig på fredagar"))
        store.changePlan("c", to: adjusted)
        #expect(try StudyStore(folder: folder).study("c").plan == adjusted)
        store.undoPlan("c")
        #expect(store.study("c").plan == PlanAdjustments())
    }

    @Test func savedStudiesWithoutOrWithBrokenChangesStillLoad() throws {
        let old = try JSONDecoder().decode(CourseStudy.self, from: Data(#"{"minutesPerDay": 45}"#.utf8))
        #expect(old.plan == PlanAdjustments())
        let broken = try JSONDecoder().decode(CourseStudy.self, from: Data(#"{"minutesPerDay": 45, "plan": 3}"#.utf8))
        #expect(broken.minutesPerDay == 45)
    }

    @Test func claudeCanOnlyUseTheCommandsWithRealTopicsAndDays() {
        let reply = #"""
            Visst: {"commands":[{"do":"rest_weekday","weekday":"friday"},{"do":"focus","topic":"Påhittat","more":true},
            {"do":"delete_everything"},{"do":"move","from":"2027-01-05","to":"2027-03-01"},{"do":"restart"}]}
            """#
        #expect(PlanAdvice.commands(from: reply, topics: names, days: plan()) == [.restWeekday(6), .restart])
    }
}
