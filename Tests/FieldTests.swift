import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct FieldTests {
    private let calendar = Swedish.calendar

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test func aMonthStartsOnTheRightWeekday() {
        // 1 December 2026 is a Tuesday.
        let days = DateField.days(of: date(2026, 12, 26))
        #expect(days.count == 32 && days[0] == nil && days[1] == date(2026, 12, 1))
        #expect(DateField.days(of: date(2027, 2, 3)).compactMap { $0 }.count == 28)
    }

    @Test func choosingADayKeepsTheTime() {
        #expect(DateField.moving(date(2026, 12, 26, 15), to: date(2027, 1, 4)) == date(2027, 1, 4, 15))
    }
}
