import Foundation
import Testing
@testable import Sno

@MainActor struct OpenTabsTests {
    @Test func theTabsAreOpenAgain() {
        let defaults = UserDefaults(suiteName: "SnoTests-\(UUID().uuidString)")!
        let first = AppState(store: .inMemory(), defaults: defaults)
        first.page = .courses
        first.selectedCourse = "a"
        first.setStudyTool(.grade, for: "a")
        first.dashboardSection = "today"
        first.mailFilter = .starred
        first.page = .settings

        let again = AppState(store: .inMemory(), defaults: defaults)
        #expect(again.page == .courses && again.selectedCourse == "a")
        #expect(again.studyTool(for: "a") == .grade)
        #expect(again.studyTool(for: "b") == .path)
        #expect(again.dashboardSection == "today" && again.mailFilter == .starred)
    }
}
