import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct TaskFileTests {
    private let file = TaskFile(url: URL.temporaryDirectory.appending(path: "SnoTests-\(UUID().uuidString)/tasks.json"))

    private func open() -> AppState { AppState(store: .inMemory(), taskFile: file) }

    @Test func ownTasksStayAndNoDemoTasksAppear() {
        let state = open()
        #expect(state.tasks.isEmpty)
        state.addTask("Läs kapitel 3")
        state.toggleTask(state.tasks[0].id)
        let again = open()
        #expect(again.tasks.map(\.title) == ["Läs kapitel 3"] && again.tasks[0].done && again.tasks[0].id == state.tasks[0].id)
        again.reset()
        #expect(again.tasks.count == 1)
    }

    @Test func aBrokenFileIsKept() throws {
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("trasig".utf8).write(to: file.url)
        #expect(open().tasks.isEmpty)
        let kept = try FileManager.default.contentsOfDirectory(atPath: file.url.deletingLastPathComponent().path())
        #expect(kept.contains { $0.contains("broken") })
    }

    @Test func ownTasksAreOnlySentToClaudeAfterAYes() {
        let state = open()
        #expect(!state.hasOwnData)
        state.addTask("HEMLIG uppgift")
        #expect(state.hasOwnData)
        #expect(Overview.items(state: state, study: nil, now: .now).contains { $0.title == "HEMLIG uppgift" && $0.fromCalendar })
    }
}
