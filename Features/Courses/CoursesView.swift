import SwiftUI

struct CoursesView: View {
    @Environment(AppState.self) private var state

    @State private var confirmDelete = false
    @Environment(StudyStore.self) private var study: StudyStore?

    var body: some View {
        let course = state.courses.first { $0.id == state.selectedCourse } ?? state.courses.first
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Kurser"), subtitle: Text("Aktiva kurser: \(state.courses.count)")) {
                PillButton(title: "Från skärmbild", icon: "camera.viewfinder") { state.overlay = .courseImport }
                PillButton(title: "Ny kurs", icon: "plus", style: .dark) { state.overlay = .newCourse }
            }
            if !state.coursesArePersistent {
                HStack(spacing: 10) {
                    Mascot(pose: .surprised, size: 44)
                    Text("Databasen kunde inte öppnas. Ändringar i kurser sparas inte.").font(.app(13, .medium))
                }
            }
            if let course {
                content(course)
            } else {
                Card { MascotEmpty(pose: .welcoming, text: "Inga kurser än. Lägg till din första med Ny kurs.", size: 110) }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .confirmationDialog("Ta bort kursen och dess kursmaterial?", isPresented: $confirmDelete) {
            Button("Ta bort", role: .destructive) {
                if let course {
                    study?.deleteAll(courseKey: course.id)
                    state.deleteCourse(course.id)
                }
            }
        }
    }

    private func content(_ course: Course) -> some View {
            HStack(alignment: .top, spacing: 18) {
                Card(padding: 12) {
                    VStack(spacing: 6) {
                        ForEach(state.courses) { item in
                            Button { state.selectedCourse = item.id } label: {
                                HStack(spacing: 12) {
                                    EmblemView(badge: state.badge(for: item))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name).font(.app(14, .semibold))
                                        Text(item.code).font(.app(11)).foregroundStyle(Paint.muted)
                                    }
                                    Spacer()
                                    if state.hasCourseData {
                                        Text(item.progress, format: .percent.precision(.fractionLength(0))).font(.app(12))
                                    }
                                }
                                .padding(12)
                                .background(item.id == course.id ? Paint.inset : .clear, in: RoundedRectangle(cornerRadius: 20))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(width: 380)
                .fixedSize(horizontal: false, vertical: true)
                .entrance(0)
                detail(course).entrance(1)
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
            Card {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Plugga i kursen").font(.app(20, .medium))
                        Text("Material, chatt, övningar och tentaträning finns under Plugg.")
                            .font(.app(12)).foregroundStyle(Paint.muted)
                    }
                    Spacer()
                    PillButton(title: "Uppgifter från skärmbild", icon: "camera.viewfinder") {
                        state.selectedCourse = course.id
                        state.overlay = .taskImport
                    }
                    PillButton(title: "Öppna Plugg", icon: "sparkles", style: .dark) {
                        state.selectedCourse = course.id
                        state.page = .study
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            if state.hasCourseData {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Uppgifter").font(.app(20, .medium))
                    if course.assignments.isEmpty { Text("Inga uppgifter än").font(.app(13)).foregroundStyle(Paint.muted) }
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
