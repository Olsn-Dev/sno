import SwiftUI

/// One button to get going: pick the course, and Snø takes you to what is next in it.
struct StartStudyButton: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    var body: some View {
        if !state.courses.isEmpty, let store {
            PillMenu(selected: true) {
                Section("Vilken kurs vill du börja med?") {
                    ForEach(state.courses) { course in
                        Button(course.name) { start(course.id, store) }
                    }
                }
            } label: {
                Label("Börja plugga", systemImage: "play.fill")
            }
        }
    }

    private func start(_ course: String, _ store: StudyStore) {
        state.startStudying(course, store: store)
    }
}

extension AppState {
    /// Takes the student to what is next in the course.
    func startStudying(_ course: String, store: StudyStore) {
        selectedCourse = course
        page = .courses
        let exam = examDate(for: course, chosen: store.study(course).examDate)
        switch store.startingPoint(course, exam: exam) {
        case .day(let today):
            beginStudy(today)
            if today.isRehearsal { setStudyTool(.grade, for: course) }
        case .level(let topic): beginLevel(topic, course: course)
        case .cards:
            cardTopics[course] = nil
            setStudyTool(.cards, for: course)
        // Without a plan the path tab is where one is made.
        case .path: setStudyTool(.path, for: course)
        }
    }
}

enum StartingPoint: Equatable {
    case day(TodayStudy), level(String), cards, path
}

extension StudyStore {
    /// Today's first level left, then the cards that are due, then the first level not cleared.
    func startingPoint(_ course: String, exam: Date?, now: Date = .now) -> StartingPoint {
        guard let exam, isPlanned(course, exam: exam, now: now) else { return .path }
        if let today = today(course, exam: exam, now: now), !today.done {
            if today.isRehearsal { return .day(today) }
            if let level = todayLevels(today, exam: exam, now: now).first(where: { !$0.cleared }) { return .level(level.topic) }
        }
        if !study(course).dueCards(at: now).isEmpty { return .cards }
        if let topic = levels(for: course, exam: exam, now: now).first(where: { !isPassed(course, $0) }) { return .level(topic) }
        return .path
    }
}
