import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct CalendarTests {
    private let calendar = Swedish.calendar

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 3) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute))!
    }

    private func client(_ events: [CalendarEvent], calendars: [CalendarInfo] = [CalendarInfo(id: "c", title: "Privat", account: "iCloud")])
        -> CalendarClient {
        CalendarClient(access: { .allowed }, requestAccess: { true }, calendars: { calendars }, events: { _ in events })
    }

    private func connected(_ events: [CalendarEvent], calendars: [CalendarInfo] = [CalendarInfo(id: "c", title: "Privat", account: "iCloud")]) async -> AppState {
        let state = AppState(store: .inMemory(), calendar: client(events, calendars: calendars))
        await state.connectCalendar()
        return state
    }

    private func event(_ id: String, _ start: Date, _ end: Date, calendar: String = "c", allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(id: id, calendarID: calendar, title: id, location: "", start: start, end: end, allDay: allDay)
    }

    @Test func anEmptyCalendarNeverShowsDemoEvents() async {
        let state = await connected([])
        #expect(state.usesRealCalendar && state.events.isEmpty)
        state.reset()
        #expect(state.events.isEmpty)
        state.disconnectCalendar()
        #expect(!state.events.isEmpty)
    }

    @Test func daysAreFilledAsInTheCalendar() async {
        let state = await connected([
            event("flerdagars", date(10, 22), date(12, 9)),
            event("slutar midnatt", date(10, 20), date(11, 0)),
            event("heldag", date(10, 0), date(10, 23, 59), allDay: true),
        ])
        #expect(Set(state.events(on: date(10, 12)).map(\.title)) == ["flerdagars", "slutar midnatt", "heldag"])
        #expect(state.events(on: date(11, 12)).map(\.title) == ["flerdagars"])
    }

    @Test func scheduleCalendarsCountAsLessonsAndCanBeHidden() async {
        let calendars = [CalendarInfo(id: "s", title: "TimeEdit", account: "Prenumeration"),
                         CalendarInfo(id: "h", title: "Svenska helgdagar", account: "iCloud")]
        let state = await connected([
            event("föreläsning", date(10, 8, 15), date(10, 10), calendar: "s"),
            event("helg", date(10, 0), date(10, 23, 59), calendar: "h", allDay: true),
        ], calendars: calendars)
        #expect(state.events.map(\.title) == ["föreläsning"])
        #expect(state.classHours(on: date(10, 12)) == 1.75)
        #expect(state.events.first?.color == .ice)
        await state.setColor(.lingon, of: calendars[0])
        #expect(state.events.first?.color == .lingon)
        await state.setColor(nil, of: calendars[0])
        #expect(state.events.isEmpty)
        // A colour shows it again, still counted as schedule.
        await state.setColor(.sun, of: calendars[0])
        #expect(state.classHours(on: date(10, 12)) == 1.75)
    }

    @Test func overlappingEventsShareTheWidthAndTheGridGrows() {
        func item(_ title: String, _ from: Date, _ to: Date) -> EventItem {
            EventItem(title: title, location: "", start: from, end: to, source: .appleCalendar)
        }
        // The night the clocks go forward.
        let day = date(28, 12)
        let slots = DayLayout.slots([item("a", date(28, 6), date(28, 8)), item("b", date(28, 7), date(28, 9)),
                                     item("c", date(28, 21), date(28, 22, 30))], on: day)
        #expect(slots.map(\.columns) == [2, 2, 1])
        #expect(slots.map(\.column) == [0, 1, 0])
        #expect(slots[0].from == 6)
        #expect(DayLayout.hours(for: slots) == 6..<23)
    }

    @Test func hidingALessonCalendarKeepsItsLessons() async {
        let other = CalendarInfo(id: "m", title: "Kurs A", account: "iCloud")
        // As saved by the version that had a checkbox for it.
        let state = await connected([event("a", date(10, 9), date(10, 10), calendar: "m")], calendars: [other])
        state.calendarRoles["m"] = CalendarRole.schedule.rawValue
        await state.setColor(nil, of: other)
        await state.setColor(nil, of: other)
        #expect(state.events.isEmpty)
        await state.setColor(.sun, of: other)
        #expect(state.classHours(on: date(10, 12)) == 1)
    }

    @Test func theStudentCanSayWhichCalendarIsTheSchedule() async {
        let own = CalendarInfo(id: "m", title: "Kurs A", account: "iCloud")
        let state = await connected([event("a", date(10, 9), date(10, 10), calendar: "m")], calendars: [own])
        #expect(state.role(of: own) == .shown)
        await state.setSchedule(true, of: own)
        #expect(state.role(of: own) == .schedule && state.events.first?.source == .timeEdit)
        await state.setSchedule(false, of: own)
        #expect(state.role(of: own) == .shown && state.events.first?.source == .appleCalendar)
    }

    @Test func theSameEventInTwoCalendarsKeepsTwoIds() async {
        let calendars = [CalendarInfo(id: "x", title: "Ett", account: ""), CalendarInfo(id: "y", title: "Två", account: "")]
        let state = await connected([event("same", date(10, 9), date(10, 10), calendar: "x"),
                                     event("same", date(10, 9), date(10, 10), calendar: "y")], calendars: calendars)
        #expect(Set(state.events.map(\.id)).count == 2)
    }

    @Test func eventsOverMidnightDoNotStretchTheDay() {
        func item(_ start: Date, _ end: Date) -> EventItem {
            EventItem(title: "x", location: "", start: start, end: end, source: .appleCalendar)
        }
        let night = item(date(10, 17), date(11, 1))
        #expect(DayLayout.hours(for: DayLayout.slots([night], on: date(10, 12))) == 8..<19)
        #expect(DayLayout.hours(for: DayLayout.slots([night], on: date(11, 12))) == 8..<19)
        // A day or longer goes above the hours.
        let trip = item(date(10, 11), date(11, 12))
        #expect(trip.inAllDayRow && DayLayout.slots([trip], on: date(10, 12)).isEmpty)
    }

    @Test func eventsAreOnlySentToClaudeAfterAYes() async {
        let now = Date.now
        let state = await connected([event("HEMLIGT MÖTE", now.addingTimeInterval(3600), now.addingTimeInterval(7200))])
        var prompts: [String] = []
        let sent = Sent()
        for consent in [nil, false, true] as [Bool?] {
            state.calendarToClaude = consent
            await state.ask("Vad har jag?", study: nil, model: .sonnet) { blocks, _, _ in
                if case .text(let prompt) = blocks[0] { await sent.add(prompt) }
                return "ok"
            }
        }
        prompts = await sent.prompts
        #expect(prompts.map { $0.contains("HEMLIGT") } == [false, false, true])
        #expect(prompts[0].contains("say that you cannot see them"))
        // The buttons are answered on the Mac and need no consent.
        state.calendarToClaude = false
        state.answer(.ahead, study: nil)
        #expect(state.assistant.last?.items.contains { $0.title == "HEMLIGT MÖTE" } == true)
    }
}

private actor Sent {
    var prompts: [String] = []
    func add(_ prompt: String) { prompts.append(prompt) }
}
