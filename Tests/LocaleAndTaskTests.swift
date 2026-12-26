import Foundation
import Testing
@testable import Sno

@Suite struct LocaleAndTaskTests {
    private func date(_ text: String) throws -> Date {
        try Date(text, strategy: .iso8601)
    }

    @Test func weekStartsOnMonday() throws {
        let week = Swedish.week(of: try date("2026-12-20T12:00:00+01:00")) // Sunday
        #expect(week.count == 7)
        #expect(week[0] == (try date("2026-12-14T00:00:00+01:00")))
    }

    @Test func timesUseTwentyFourHoursInStockholm() throws {
        #expect(Swedish.time(try date("2026-12-19T13:05:00Z")) == "14:05")
        #expect(Swedish.time(try date("2026-06-19T13:05:00Z")) == "15:05") // summer time
    }

    @Test(arguments: [
        ("2026-12-18T23:59:00+01:00", TaskSection.overdue),
        ("2026-12-19T00:00:00+01:00", .today),
        ("2026-12-19T23:59:00+01:00", .today),
        ("2026-12-20T00:00:00+01:00", .tomorrow),
        ("2026-12-21T00:00:00+01:00", .later),
    ])
    func taskSections(due: String, expected: TaskSection) throws {
        let now = try date("2026-12-19T12:00:00+01:00")
        #expect(TaskSection.of(try date(due), now: now) == expected)
    }

    @MainActor @Test func togglingATaskUpdatesTheOpenCount() throws {
        let state = AppState(store: .inMemory())
        let task = try #require(state.tasks.first { !$0.done })
        let before = state.openTaskCount
        state.toggleTask(task.id)
        #expect(state.openTaskCount == before - 1)
        state.toggleTask(task.id)
        #expect(state.openTaskCount == before)
    }
}
