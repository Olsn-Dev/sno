import SwiftUI

/// What is known about a course: its tasks, time, and what Canvas says. The course can also be removed here.
struct CourseAbout: View {
    let course: Course
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var study: StudyStore?
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            detail(course)
        }
        .confirmationDialog("Ta bort kursen och dess kursmaterial?", isPresented: $confirmDelete) {
            Button("Ta bort", role: .destructive) {
                study?.deleteAll(courseKey: course.id)
                state.deleteCourse(course.id)
            }
        }
    }

    private func detail(_ course: Course) -> some View {
        VStack(spacing: 18) {
            HStack(spacing: 18) {
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: course.code).font(.app(12)).foregroundStyle(Paint.muted)
                        HStack(spacing: 12) {
                            EmblemButton(key: course.id, name: course.name, size: 46)
                            Text(course.name).font(.app(30, .light)).lineLimit(1)
                            Spacer()
                            CircleButton(icon: "trash", label: "Ta bort kursen", size: 34) { confirmDelete = true }
                        }
                    }
                }
                if state.hasCourseData {
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Betyg").font(.app(12)).foregroundStyle(Paint.muted)
                        Text(course.grade).font(.app(40, .light))
                    }
                }
                .frame(width: 180)
                Card(dark: true) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Framsteg").font(.app(12)).opacity(0.6)
                        Text(course.progress, format: .percent.precision(.fractionLength(0))).font(.app(40, .light))
                    }
                }
                .frame(width: 180)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            FocusTimeLine(course: course.id)
            CourseTasksCard(course: course).id(course.id)
            if state.hasCourseData {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Inlämningar").font(.app(20, .medium))
                    if course.assignments.isEmpty { Text("Inga inlämningar än").font(.app(13)).foregroundStyle(Paint.muted) }
                    ForEach(course.assignments.sorted { $0.due < $1.due }) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.app(13, .semibold))
                                Text("Senast \(Swedish.string(item.due, .dateTime.day().month().hour().minute()))")
                                    .font(.app(11)).foregroundStyle(Paint.muted)
                            }
                            Spacer()
                            status(item)
                                .font(.app(11, .medium))
                                .padding(.horizontal, 12).padding(.vertical, 5)
                                .foregroundStyle(item.status == .notStarted ? Paint.onAccent : .ink)
                                .background(item.status == .notStarted ? Paint.accent : .surface, in: Capsule())
                        }
                        .padding(14)
                        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Anslag").font(.app(20, .medium))
                    if course.announcements.isEmpty { Text("Inga anslag än").font(.app(13)).foregroundStyle(Paint.muted) }
                    ForEach(course.announcements, id: \.self) { text in
                        Label(text, systemImage: "megaphone").font(.app(13))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
                    }
                }
            }
            } else {
                Text("Inlämningar, betyg och anslag kommer med Canvas-kopplingen.")
                    .font(.app(12)).foregroundStyle(Paint.muted)
            }
        }
    }

    private func status(_ item: Assignment) -> Text {
        switch item.status {
        case .notStarted: Text("Att göra")
        case .submitted: Text("Inlämnad")
        case .graded: Text("Betyg \(item.grade ?? "–")")
        }
    }
}
