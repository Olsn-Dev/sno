import SwiftUI

/// Everything for studying a course in one place: its material, and what Snø can do with it.
struct StudyPageView: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?
    /// The sitting being ended, and the one whose cards are shown.
    @State private var ending: StudySession?
    @State private var testing: StudySession?
    @State private var wantsCards: StudySession?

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
                if let session = state.studySession, session.courseKey == course.id {
                    SessionBar(session: session, onCards: { testing = session }, onEnd: { ending = session }) {
                        store?.guides[session.courseKey] = nil
                        state.endStudy()
                    }
                }
                HStack(alignment: .top, spacing: 18) {
                    ScrollView {
                        MaterialCard(courseKey: course.id)
                    }
                    .scrollIndicators(.never)
                    // Narrower in a small window, so that the tools keep room.
                    .containerRelativeFrame(.horizontal) { width, _ in min(360, max(250, width * 0.27)) }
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
        // The cards open once the first sheet is gone, since two cannot be up at once.
        .sheet(item: $ending, onDismiss: { testing = wantsCards; wantsCards = nil }) { session in
            if let store {
                let ticks = store.countsAsDay(session, exam: state.examDate(for: session.courseKey,
                                                                            chosen: store.study(session.courseKey).examDate))
                let dayTopics = session.isLevel ? store.today(session.courseKey, exam: state.examDate(
                    for: session.courseKey, chosen: store.study(session.courseKey).examDate))?.topics : nil
                ReflectionSheet(session: session, store: store, ticksDay: ticks, dayTopics: dayTopics) { toCards in
                    // Also without an evaluation the sitting happened.
                    if ticks { store.setDone(session.courseKey, session.startedAt, true, topics: dayTopics ?? session.topics) }
                    store.guides[session.courseKey] = nil
                    if toCards { wantsCards = session }
                    state.endStudy()
                    ending = nil
                }
            }
        }
        .sheet(item: $testing) { session in
            if let store { SessionCards(courseKey: session.courseKey, topics: session.topics, topic: session.topic, store: store) }
        }
    }
}
