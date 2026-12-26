import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct AssistantTests {
    private let state = AppState(store: .inMemory())
    /// Wednesday 2026-12-30 12:00 in Stockholm.
    private let now = Swedish.calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12))!

    private func date(_ days: Int, _ hour: Int) -> Date {
        let day = Swedish.calendar.date(byAdding: .day, value: days, to: Swedish.calendar.startOfDay(for: now))!
        return Swedish.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    private func fill() {
        state.tasks = [
            TaskItem(title: "Sen", due: date(-1, 9)), TaskItem(title: "Idag", due: date(0, 18)),
            TaskItem(title: "Klar", due: date(0, 18), done: true), TaskItem(title: "Nästa vecka", due: date(5, 9)),
            TaskItem(title: "Långt bort", due: date(30, 9)),
        ]
        state.events = [EventItem(title: "Inlämning: värmepumpsrapport", location: "Studium", start: date(3, 16),
                                  end: date(3, 17), source: .canvas)]
        state.mails = [MailThread(sender: "Karin", subject: "Rapporten", messages: ["HEMLIGT INNEHÅLL"], date: date(0, 8), unread: true)]
    }

    @Test func theButtonsAreAnsweredByCode() {
        fill()
        let items = Overview.items(state: state, study: nil, now: now)
        func titles(_ question: Overview.Question) -> [String] {
            Overview.answer(question, from: items, now: now).filter { $0.kind == .task }.map(\.title)
        }
        #expect(titles(.overdue) == ["Sen"])
        #expect(titles(.today) == ["Idag"])
        // The week ends on Sunday the 3rd.
        #expect(titles(.week) == ["Idag"])
        #expect(titles(.ahead) == ["Sen", "Idag", "Nästa vecka"])
        #expect(Overview.answer(.ahead, from: items, now: now).contains { $0.kind == .event })
        #expect(!items.contains { $0.title == "Klar" || $0.title == "Långt bort" })
        state.answer(.today, study: nil, now: now)
        #expect(state.assistant.last?.fromClaude == false)
    }

    @Test func onlyAClearDoubleInTheCalendarIsHidden() {
        func event(_ title: String, _ day: Int) -> EventItem {
            EventItem(title: title, location: "Studium", start: date(day, 16), end: date(day, 17), source: .canvas)
        }
        state.events = [event("Inlämning: värmepumpsrapport", 3), event("Inlämning: annan sak", 3),
                        event("Inlämning: värmepumpsrapport", 6)]
        let assignment = Assignment(title: "Värmepumpsrapport", due: date(3, 17))
        let course = Course(id: "c", name: "K", code: "", progress: 0, assignments: [assignment], announcements: [], grade: "")
        state.replaceCoursesForTesting([course])
        let events = Overview.items(state: state, study: nil, now: now).filter { $0.kind == .event }
        #expect(events.map(\.title) == ["Inlämning: annan sak", "Inlämning: värmepumpsrapport"])
    }

    @Test func mailIsOnlySentWhenAskedAboutAndNeverItsContents() {
        fill()
        let items = Overview.items(state: state, study: nil, now: now)
        #expect(!Assistant.prompt(question: "Vad har jag?", items: items, history: [], now: now).contains("Rapporten"))
        let asked = Assistant.prompt(question: "Några nya mejl?", items: items, history: [], now: now)
        #expect(asked.contains("Rapporten") && !asked.contains("HEMLIGT"))
    }

    @Test func onlyRealItemsAreShownFromAReply() async {
        fill()
        let first = Overview.items(state: state, study: nil, now: now)[0].id
        await state.ask("Vad är viktigast?", study: nil, model: .sonnet, now: now) { _, _, _ in
            "Börja här.\n===\n{\"ids\": [\"\(first)\", \"zz9\"], \"fromData\": true}"
        }
        #expect(state.assistant.last?.text == "Börja här.")
        #expect(state.assistant.last?.items.map(\.id) == [first])
        #expect(state.assistant.last?.outsideData == false)
    }

    @Test func daysAreWordedByCode() {
        #expect(Overview.when(date(1, 9), now: now).hasSuffix("09:00, i morgon"))
        #expect(Overview.when(date(5, 9), now: now).contains("om 5 dagar"))
        #expect(Overview.when(date(-3, 9), now: now).contains("för 3 dagar sedan"))
    }
}
