import Foundation
import Testing
@testable import Sno

/// A student followed day by day, the way the app runs the plan.
@MainActor @Suite struct PlanSimulationTests {
    private let calendar = Swedish.calendar

    private func store() throws -> StudyStore {
        try StudyStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
    }

    /// Clears what is planned each day, except on the days missed. Returns what the upcoming plan had lost on
    /// some morning, and what was brought up again although something new was still waiting.
    private func follow(missing: Set<Int>, endingEarly: Set<Int> = [], levelsBeforeEnding: Int = 1) throws -> (lost: [String], early: [String], left: Int) {
        let store = try store()
        let names = (1...20).map { "T\($0)" }
        store.update("a") { study in
            study.minutesPerDay = 90
            for name in names { study.record(topic: name, score: 0.5) }
        }
        let first = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let exam = calendar.date(byAdding: .day, value: 14, to: first)!
        let courses = [PlanTalk.Course(key: "a", name: "A", exam: exam)]
        var lost: [String] = [], early: [String] = []
        for number in 0..<13 {
            let now = calendar.date(byAdding: .day, value: number, to: first)!.addingTimeInterval(9 * 3_600)
            store.placeAllMissed(courses, now: now)
            store.logPlan("a", exam: exam, now: now)
            let waiting = names.filter { !store.isPassed("a", $0) }
            let plan = store.plan(for: "a", exam: exam, now: now)
            let room = plan.count { !$0.isRest && !$0.isRehearsal } * 2
            if waiting.count <= room {
                let coming = Set(plan.flatMap(\.topics))
                lost += waiting.filter { !coming.contains($0) }.map { "day \(number): \($0)" }
            }
            let today = store.today("a", exam: exam, now: now)?.topics ?? []
            if waiting.count >= today.count {
                early += today.filter { store.isPassed("a", $0) }.map { "day \(number): \($0)" }
            }
            guard !missing.contains(number) else { continue }
            // One level, and then no more today.
            let done = endingEarly.contains(number) ? Array(today.prefix(levelsBeforeEnding)) : today
            store.update("a") { study in
                for topic in done { study.passed[topic.lowercased()] = now }
                study.tested = now
            }
            if endingEarly.contains(number) { store.endDay(courses, now: now) }
        }
        return (lost, early, names.count { !store.isPassed("a", $0) })
    }

    @Test(arguments: [[], [2], [0], [3, 4, 5]] as [Set<Int>])
    func noLevelDropsOutWhenDaysAreMissed(missing: Set<Int>) throws {
        let result = try follow(missing: missing)
        #expect(result.lost.isEmpty)
        #expect(result.early.isEmpty)
        #expect(result.left == 0)
    }

    @Test(arguments: [0, 1], [[2, 8], [1, 2, 3], [4, 5, 9]] as [Set<Int>])
    func noLevelDropsOutWhenDaysAreEndedEarly(cleared: Int, days: Set<Int>) throws {
        let result = try follow(missing: [6], endingEarly: days, levelsBeforeEnding: cleared)
        #expect(result.lost.isEmpty)
        #expect(result.early.isEmpty)
    }

    @Test func repeatsAreSpreadOnceEverythingIsCleared() throws {
        let store = try store()
        let first = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let exam = calendar.date(byAdding: .day, value: 14, to: first)!
        store.update("a") { study in
            study.minutesPerDay = 45
            for number in 1...6 {
                study.record(topic: "T\(number)", score: number == 1 ? 0.3 : 0.9)
                study.passed["t\(number)"] = first
            }
        }
        var seen: [String] = []
        for number in 0..<12 {
            let now = calendar.date(byAdding: .day, value: number, to: first)!.addingTimeInterval(9 * 3_600)
            store.logPlan("a", exam: exam, now: now)
            let today = try #require(store.today("a", exam: exam, now: now)?.topics)
            seen += today
            store.setDone("a", now, true, topics: today)
        }
        #expect(Set(seen).count == 6)
    }

    @Test func aDaySetByHandStillStands() throws {
        let store = try store()
        let first = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let exam = calendar.date(byAdding: .day, value: 14, to: first)!
        let day = calendar.date(byAdding: .day, value: 3, to: first)!
        store.update("a") { study in
            study.minutesPerDay = 45
            for number in 1...6 { study.record(topic: "T\(number)", score: 0.5) }
            study.plan.start = first
            study.plan.fixed[day] = ["T6", "T5"]
        }
        let later = calendar.date(byAdding: .day, value: 1, to: first)!
        let plan = store.plan(for: "a", exam: exam, now: later)
        #expect(plan.first { $0.date == day }?.topics == ["T6", "T5"])
        #expect(Set(plan.flatMap(\.topics)).count == 6)
    }

    @Test func theCapIsSharedBetweenCourses() throws {
        let store = try store()
        let exam = Date.now.addingTimeInterval(30 * 86_400)
        let keys = ["a", "b", "c", "d"]
        for key in keys {
            store.update(key) { study in
                study.levelsPerDay = 3
                for number in 1...9 { study.record(topic: "\(key)\(number)", score: 0.5) }
            }
        }
        store.activeCourses = keys
        #expect(keys.reduce(0) { $0 + store.levelsPerDay($1, exam: exam) } == 6)
        store.dayCap = 12
        #expect(keys.reduce(0) { $0 + store.levelsPerDay($1, exam: exam) } == 12)
    }

    @Test func minutesSavedBeforeBecomeTheSameNumberOfLevels() throws {
        func levels(_ json: String) throws -> Int {
            try JSONDecoder().decode(CourseStudy.self, from: Data(json.utf8)).levelsPerDay
        }
        #expect(try levels(#"{"minutesPerDay": 135}"#) == 3)
        #expect(try levels(#"{"minutesPerDay": 180, "levelMinutes": [90, 90, 90]}"#) == 4)
        #expect(try levels(#"{"minutesPerDay": 90, "levelMinutes": [47, 47, 47]}"#) == 2)
        #expect(try levels(#"{}"#) == 2)
        #expect(try levels(#"{"levelsPerDay": 5}"#) == 5)
    }

    @Test func undoPutsBackBothThePlanAndTheAmountButNeverOverLaterChanges() async throws {
        let store = try store()
        let exam = Date.now.addingTimeInterval(20 * 86_400)
        store.update("a") { study in
            study.levelsPerDay = 3
            for number in 1...6 { study.record(topic: "T\(number)", score: 0.5) }
        }
        store.changePlan("a", to: PlanAdjustments(), levels: 2)
        store.undoPlan("a")
        #expect(store.study("a").levelsPerDay == 3)
        store.ask = { _, _, _ in #"{"reply": "Ok.", "courses": [{"number": 1, "levels_per_day": 2}]}"# }
        await store.tellSnow("för mycket", courses: [.init(key: "a", name: "A", exam: exam)], model: .sonnet)
        store.changePlan("a", to: store.study("a").plan, levels: 4)
        store.undoPlanTalk()
        #expect(store.study("a").levelsPerDay == 4)
    }

    @Test func aBreakPilesNothingOn() throws {
        let store = try store()
        let first = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let exam = calendar.date(byAdding: .day, value: 20, to: first)!
        store.update("a") { study in
            study.minutesPerDay = 90
            for number in 1...12 { study.record(topic: "T\(number)", score: 0.5) }
        }
        store.logPlan("a", exam: exam, now: first)
        store.update("a") { study in
            study.days = (0..<4).map { StudyDayLog(date: calendar.date(byAdding: .day, value: $0, to: first)!, topics: ["T1", "T2"]) }
        }
        let later = calendar.date(byAdding: .day, value: 4, to: first)!
        store.placeAllMissed([.init(key: "a", name: "A", exam: exam)], now: later)
        #expect(store.welcomeBack && store.placements.isEmpty)
        #expect(store.missedDays("a", now: later).isEmpty)
        #expect(store.plan(for: "a", exam: exam, now: later).first?.topics.count == 2)
    }

    @Test func aFreeWeekdayCanBeStudiedOnce() throws {
        let monday = calendar.date(from: DateComponents(year: 2027, month: 1, day: 4))!
        let saturday = calendar.date(byAdding: .day, value: 5, to: monday)!
        var plan = PlanAdjustments()
        plan.restWeekdays = [7]
        let changed = plan.applying([.studyDate(saturday)], now: monday, calendar: calendar) { _ in [] }
        let days = StudyPlan.make(topics: [PlanTopic(name: "A", weight: 1, mastery: nil)], from: monday,
                                  exam: calendar.date(byAdding: .day, value: 12, to: monday)!, minutesPerDay: 45,
                                  adjustments: try #require(changed), calendar: calendar)
        #expect(days.first { $0.date == saturday }?.isRest == false)
    }

    @Test func theDayCanBeEndedAlsoWhenEveryDayIsFull() throws {
        let store = try store()
        let now = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)).addingTimeInterval(9 * 3_600)
        let exam = calendar.date(byAdding: .day, value: 20, to: now)!
        let keys = ["a", "b", "c"]
        for key in keys {
            store.update(key) { study in
                study.levelsPerDay = 2
                for number in 1...20 { study.record(topic: "\(key)\(number)", score: 0.5) }
            }
        }
        // A course with nothing in it takes no share.
        store.activeCourses = keys + ["empty"]
        #expect(keys.reduce(0) { $0 + store.levelsPerDay($1, exam: exam, now: now) } == 6)
        let courses = keys.map { PlanTalk.Course(key: $0, name: $0, exam: exam) }
        for key in keys {
            store.logPlan(key, exam: exam, now: now)
            let first = try #require(store.today(key, exam: exam, now: now)?.topics.first)
            store.update(key) {
                $0.passed[first.lowercased()] = now
                $0.tested = now
            }
        }
        store.endDay(courses, now: now)
        #expect(!store.canEndDay(courses, now: now))
        #expect(!store.placementsBefore.isEmpty)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        #expect(keys.allSatisfy { store.missedDays($0, now: tomorrow).isEmpty })
    }

    @Test func oneMissedDayAWeekLeavesTheStreak() throws {
        let store = try store()
        // A Monday, so that the days fall in one week.
        let monday = calendar.date(from: DateComponents(year: 2027, month: 1, day: 4))!
        func day(_ number: Int) -> Date { calendar.date(byAdding: .day, value: number, to: monday)! }
        store.update("a") { study in
            study.days = (0..<5).map { StudyDayLog(date: day($0), topics: ["T"]) }
            study.goals = [day(0), day(1), day(3), day(4)]
        }
        #expect(store.streak(["a"], now: day(4)) == 4)
        store.update("a") { $0.goals = [day(0), day(3), day(4)] }
        #expect(store.streak(["a"], now: day(4)) == 2)
    }

    @Test func daysEndedByHandDoNotBreakTheStreakButMissedDaysDo() throws {
        let store = try store()
        // A Monday, so that the days fall in one week.
        let monday = calendar.date(from: DateComponents(year: 2027, month: 1, day: 4))!
        func day(_ number: Int) -> Date { calendar.date(byAdding: .day, value: number, to: monday)! }
        store.update("a") { study in
            study.days = [StudyDayLog(date: day(0), topics: ["T"]),
                          StudyDayLog(date: day(1), topics: ["T"], movedTo: day(5), auto: true, dropped: true, ended: true),
                          // As the button left it before days were marked.
                          StudyDayLog(date: day(2), topics: ["T"], movedTo: day(5), auto: true, dropped: true)]
            study.plan.fixed[day(2)] = []
            study.goals = [day(0)]
        }
        #expect(store.streak(["a"], now: day(3)) == 1)
        // Let go after a break, or with no room for every level: still missed.
        store.update("a") {
            $0.days[1].ended = nil
            $0.days[2].movedTo = nil
        }
        #expect(store.streak(["a"], now: day(3)) == 0)
    }

    @Test func endingTheDayAlsoTakesCoursesThatASittingTickedOff() throws {
        let store = try store()
        let now = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)).addingTimeInterval(9 * 3_600)
        let exam = calendar.date(byAdding: .day, value: 14, to: now)!
        let keys = ["a", "b"]
        for key in keys {
            store.update(key) { study in
                study.levelsPerDay = 3
                for number in 1...10 { study.record(topic: "\(key)\(number)", score: 0.5) }
            }
            store.logPlan(key, exam: exam, now: now)
        }
        // One level cleared in "a", and a sitting that ticked off the whole day.
        let planned = try #require(store.today("a", exam: exam, now: now)?.topics)
        store.update("a") {
            $0.passed[planned[0].lowercased()] = now
            $0.tested = now
        }
        store.setDone("a", now, true, topics: planned)
        store.endDay(keys.map { PlanTalk.Course(key: $0, name: $0, exam: exam) }, now: now)
        #expect(store.today("a", exam: exam, now: now)?.topics ?? [planned[0]] == [planned[0]])
        #expect(store.today("b", exam: exam, now: now) == nil)
        #expect(store.isDone("a", now))
        let later = store.plan(for: "a", exam: exam, now: now).dropFirst().flatMap(\.topics)
        #expect(planned.dropFirst().allSatisfy(later.contains))
    }

    @Test func aDayTickedOffByASittingStillHasItsUnclearedLevelsMovedAtMidnight() throws {
        let store = try store()
        let now = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)).addingTimeInterval(9 * 3_600)
        let exam = calendar.date(byAdding: .day, value: 14, to: now)!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        store.update("a") { study in
            study.levelsPerDay = 3
            for number in 1...10 { study.record(topic: "a\(number)", score: 0.5) }
        }
        store.logPlan("a", exam: exam, now: now)
        let planned = try #require(store.today("a", exam: exam, now: now)?.topics)
        store.update("a") { $0.passed[planned[0].lowercased()] = now }
        store.setDone("a", now, true, topics: planned)
        #expect(store.missedDays("a", now: tomorrow).count == 1)
        store.placeAllMissed([.init(key: "a", name: "A", exam: exam)], now: tomorrow)
        #expect(!store.welcomeBack)
        #expect(store.missedDays("a", now: tomorrow).isEmpty)
        let coming = store.plan(for: "a", exam: exam, now: tomorrow).flatMap(\.topics)
        #expect(planned.dropFirst().allSatisfy(coming.contains))

        // What the student ticks off by hand is left alone.
        store.undoPlacements()
        store.update("a") { $0.days[0].kept = nil; $0.days[0].movedTo = nil }
        store.setDone("a", now, true, byHand: true)
        #expect(store.missedDays("a", now: tomorrow).isEmpty)
    }
}
