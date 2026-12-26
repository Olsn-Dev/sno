import Foundation

extension Page {
    /// The pages Snø opens on again. Settings and the like are visits, not places to come back to.
    static let remembered: [Page] = [.dashboard, .courses, .study, .inbox, .calendar, .tasks]
}

extension AppState {
    /// The course the study page shows: the chosen one, or the first.
    private var shownCourse: String {
        (courses.first { $0.id == selectedCourse } ?? courses.first)?.id ?? selectedCourse ?? ""
    }

    /// Each course remembers which half of the study page was open.
    var studyMode: StudyMode {
        get { studyMode(for: shownCourse) }
        set { studyModes[shownCourse] = String(describing: newValue) }
    }

    func studyMode(for course: String) -> StudyMode {
        StudyMode.allCases.first { String(describing: $0) == studyModes[course] } ?? .course
    }

    func studyTool(for course: String, mode: StudyMode) -> CladeTab {
        studyTools["\(course)|\(mode)"].flatMap(CladeTab.init).flatMap { mode.tools.contains($0) ? $0 : nil } ?? mode.tools[0]
    }

    func setStudyTool(_ tool: CladeTab, for course: String, mode: StudyMode) {
        studyTools["\(course)|\(mode)"] = tool.rawValue
    }

    func restoreTabs() {
        if let name = defaults.string(forKey: "lastPage"),
           let last = Page.remembered.first(where: { String(describing: $0) == name }) { page = last }
        selectedCourse = defaults.string(forKey: "selectedCourse")
        studyModes = defaults.dictionary(forKey: "studyModes") as? [String: String] ?? [:]
        studyTools = defaults.dictionary(forKey: "studyTools") as? [String: String] ?? [:]
        dashboardSection = defaults.string(forKey: "dashboardSection")
        let filter = defaults.string(forKey: "mailFilter")
        mailFilter = MailFilter.allCases.first { String(describing: $0) == filter } ?? .inbox
    }
}
