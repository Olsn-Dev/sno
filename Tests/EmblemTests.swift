import AppKit
import Testing
@testable import Sno

@MainActor @Suite struct EmblemTests {
    @Test func everySymbolIsInTheCatalog() {
        #expect(Emblem.symbols.count == 36)
        #expect(Emblem.symbols.allSatisfy { NSImage(named: "symbol-\($0)") != nil })
    }

    @Test func coursesGetASymbolThatCanBeChanged() {
        let state = AppState(store: .inMemory())
        let course = state.courses.first { $0.name == "Hållfasthetslära" }!
        #expect(state.badge(for: course).symbol == "gears")
        #expect(Emblem.automatic(for: "Flervariabelanalys").symbol == "pi" && Emblem.automatic(for: "Reglerteknik").symbol == "robot")
        #expect(Emblem.automatic(for: "Något helt annat") == Emblem.automatic(for: "Något helt annat"))
        state.badges[course.id] = Emblem(symbol: "music", color: "sun")
        #expect(state.badge(for: course) == Emblem(symbol: "music", color: "sun"))
    }

    @Test func aTaskShowsItsCourseOrWhereItLives() {
        let state = AppState(store: .inMemory())
        let course = state.courses.first!
        #expect(state.badge(for: TaskItem(title: "a", course: course.id)) == state.badge(for: course))
        #expect(state.badge(for: TaskItem(title: "b", tag: "📚 \(course.name)")) == state.badge(for: course))
        #expect(state.badge(for: TaskItem(title: "c", remote: RemoteTask(id: "1", projectId: "p"))) == state.badge(key: Emblem.tickTickKey))
        #expect(state.badge(for: TaskItem(title: "d")) == state.badge(key: Emblem.ownKey))
    }
}
