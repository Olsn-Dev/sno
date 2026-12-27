import Foundation

extension Page {
    /// The pages Snø opens on again. Settings and the like are visits, not places to come back to.
    static let remembered: [Page] = [.dashboard, .courses, .inbox, .calendar, .tasks]
}

extension AppState {
    /// The course the study page shows: the chosen one, or the first.
    private var shownCourse: String {
        (courses.first { $0.id == selectedCourse } ?? courses.first)?.id ?? selectedCourse ?? ""
    }

    /// Each course remembers which half of the study page was open.
    func studyTool(for course: String) -> CladeTab {
        studyTools[course].flatMap(CladeTab.init) ?? .path
    }

    func setStudyTool(_ tool: CladeTab, for course: String) {
        studyTools[course] = tool.rawValue
    }

    func restoreTabs() {
        if let name = defaults.string(forKey: "lastPage"),
           let last = Page.remembered.first(where: { String(describing: $0) == name }) { page = last }
        // Studying used to have a page of its own.
        if defaults.string(forKey: "lastPage") == "study" { page = .courses }
        selectedCourse = defaults.string(forKey: "selectedCourse")
        studyTools = defaults.dictionary(forKey: "studyTools") as? [String: String] ?? [:]
        dashboardSection = defaults.string(forKey: "dashboardSection")
        let filter = defaults.string(forKey: "mailFilter")
        mailFilter = MailFilter.allCases.first { String(describing: $0) == filter } ?? .inbox
    }
}
