import SwiftUI

/// Everything for studying a course in one place: its material, and what Snø can do with it.
struct StudyPageView: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    var body: some View {
        @Bindable var state = state
        let course = state.courses.first { $0.id == state.selectedCourse } ?? state.courses.first
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: Text("Plugg"), subtitle: Text(verbatim: course?.name ?? "")) {
                CapsulePicker(options: StudyMode.allCases, selection: $state.studyMode) { Text($0.title) }
            }
            if let course {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(state.courses) { item in
                            Button { state.selectedCourse = item.id } label: {
                                HStack(spacing: 6) {
                                    EmblemView(badge: state.badge(for: item), size: 24)
                                    Text(verbatim: item.name).font(.app(12, .medium))
                                }
                                    .padding(.leading, 5).padding(.trailing, 14).frame(height: 34)
                                    .foregroundStyle(item.id == course.id ? Paint.onStrong : .ink)
                                    .background(item.id == course.id ? Paint.strong : .inset, in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(item.id == course.id ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.never)
                HStack(alignment: .top, spacing: 18) {
                    ScrollView {
                        MaterialCard(courseKey: course.id)
                    }
                    .scrollIndicators(.never)
                    .frame(width: 360)
                    Card {
                        if let store {
                            StudyTools(courseKey: course.id, store: store, mode: state.studyMode)
                        } else {
                            MascotEmpty(pose: .surprised, text: "Studiedatabasen kunde inte öppnas.")
                        }
                    }
                }
                // Nothing typed or shown for one course carries over to the next.
                .id(course.id)
            } else {
                Card { MascotEmpty(pose: .welcoming, text: "Inga kurser än. Lägg till din första under Kurser.", size: 110) }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
