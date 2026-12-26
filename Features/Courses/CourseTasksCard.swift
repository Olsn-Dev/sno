import SwiftUI

/// The course's own tasks: what is left, what was done this week, and a field for a new one.
struct CourseTasksCard: View {
    let course: Course
    @Environment(AppState.self) private var state
    @State private var draft = ""

    var body: some View {
        let week = Swedish.calendar.dateInterval(of: .weekOfYear, for: .now)!
        let tasks = state.tasks(for: course)
        let open = tasks.filter { !$0.done }
        let cleared = tasks.filter { $0.completedAt.map(week.contains) ?? false }
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Uppgifter").font(.app(20, .medium))
                    Spacer()
                    PillButton(title: "Från skärmbild", icon: "camera.viewfinder") {
                        state.selectedCourse = course.id
                        state.overlay = .taskImport
                    }
                }
                HStack {
                    TextField("Ny uppgift i kursen, till exempel: Labbrapport på fredag", text: $draft)
                        .snoField()
                        .onSubmit(add)
                    PillButton(title: "Lägg till", style: .dark, action: add)
                }
                ForEach(open) { TaskRow(task: $0) }
                if open.isEmpty { Text("Inget att göra i kursen.").font(.app(12)).foregroundStyle(Paint.muted) }
                if !cleared.isEmpty {
                    Text("Klara denna vecka").font(.app(13, .semibold)).padding(.top, 6)
                    ForEach(cleared) { TaskRow(task: $0) }
                }
            }
        }
    }

    private func add() {
        guard !draft.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let read = TaskText.read(draft, courses: state.courses)
        state.addTask(read.title, due: read.due, allDay: read.allDay, course: course.id)
        draft = ""
    }
}
