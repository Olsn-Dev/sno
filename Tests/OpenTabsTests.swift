import Foundation
import Testing
@testable import Sno

@MainActor struct OpenTabsTests {
    @Test func theTabsAreOpenAgain() {
        let defaults = UserDefaults(suiteName: "SnoTests-\(UUID().uuidString)")!
        let first = AppState(store: .inMemory(), defaults: defaults)
        first.page = .study
        first.selectedCourse = "a"
        first.studyModes["a"] = "exam"
        first.setStudyTool(.grade, for: "a", mode: .exam)
        first.dashboardSection = "today"
        first.mailFilter = .starred
        first.page = .settings

        let again = AppState(store: .inMemory(), defaults: defaults)
        #expect(again.page == .study && again.selectedCourse == "a")
        #expect(again.studyMode(for: "a") == .exam && again.studyMode(for: "b") == .course)
        #expect(again.studyTool(for: "a", mode: .exam) == .grade)
        #expect(again.studyTool(for: "b", mode: .exam) == .status)
        #expect(again.dashboardSection == "today" && again.mailFilter == .starred)
    }
}
