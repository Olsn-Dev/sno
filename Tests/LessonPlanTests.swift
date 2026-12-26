import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct LessonPlanTests {
    private func date(_ day: Int, _ hour: Int) -> Date {
        Swedish.calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
    }

    private func lesson(_ title: String, _ day: Int, source: EventSource = .timeEdit) -> EventItem {
        EventItem(title: title, location: "", start: date(day, 10), end: date(day, 12), source: source)
    }

    @Test func lessonsBecomeThingsToDoBeforeThem() async {
        var model = LocalModel.none
        model.lessonKind = { $0 == "Pass A" ? .lab : .other }
        let state = AppState(store: .inMemory(), mailModel: model)
        state.events = [lesson("Laboration Termodynamik", 11), lesson("Pass A", 12), lesson("Lunch", 12),
                        lesson("Tentamen Reglerteknik", 25), lesson("Föreläsning långt bort", 25),
                        lesson("Labb privat", 11, source: .appleCalendar)]
        let found = await state.suggestedTasks(now: date(9, 8))
        #expect(found.map(\.title) == ["Förbered labben: Termodynamik", "Förbered labben: Pass A",
                                       "Plugga inför tentan: Reglerteknik"])
        #expect(found.map(\.due) == [date(10, 0), date(11, 0), date(22, 0)])
        #expect(found[0].course == "demo:1FA527")
        // What has been added is not suggested again.
        state.addTask(found[0].title, due: found[0].due, course: found[0].course)
        #expect(await state.suggestedTasks(now: date(9, 8)).count == 2)
    }
}
