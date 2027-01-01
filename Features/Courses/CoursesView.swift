import SwiftUI

/// Everything about a course in one place: its material, what Snø can do with it, and what is known about it.
struct CoursesView: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?
    /// The sitting being ended, and the one whose cards are shown.
    @State private var ending: StudySession?
    @State private var testing: StudySession?
    @State private var wantsCards: StudySession?

    /// The sitting last put aside in a course. A day of study is only good the same day.
    private func waiting(_ course: String) -> PausedSession? {
        state.pausedSessions.last {
            $0.courseKey == course && ($0.isLevel || Swedish.calendar.isDateInToday($0.pausedAt))
        }
    }

    var body: some View {
        @Bindable var state = state
        let course = state.courses.first { $0.id == state.selectedCourse } ?? state.courses.first
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: Text("Kurser"), subtitle: state.showsStudyWeek ? Text("Pluggkalender") : Text(verbatim: course?.name ?? "")) {
                if !state.courses.isEmpty, store != nil {
                    CapsulePicker(options: [false, true], selection: $state.showsStudyWeek) {
                        Text($0 ? "Pluggkalender" : "Kurs")
                    }
                }
                PillButton(title: "Från skärmbild", icon: "camera.viewfinder") { state.overlay = .courseImport }
                PillButton(title: "Ny kurs", icon: "plus", style: .dark) { state.overlay = .newCourse }
            }
            if !state.coursesArePersistent {
                HStack(spacing: 10) {
                    Mascot(pose: .surprised, size: 44)
                    Text("Databasen kunde inte öppnas. Ändringar i kurser sparas inte.").font(.app(13, .medium))
                }
            }
            if state.showsStudyWeek, !state.courses.isEmpty, let store {
                StudyWeekView(store: store)
            } else if let course {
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
                            .contextMenu {
                                Button("Ta bort kursen …", role: .destructive) { state.courseToDelete = item }
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
                if let session = state.studySession, session.courseKey == course.id {
                    SessionBar(session: session, onCards: { testing = session }, onEnd: { ending = session }, onPause: {
                        state.pauseStudy(test: store?.tests[session.courseKey])
                        // Back to the path, where the level now says that it is paused.
                        state.setStudyTool(.path, for: session.courseKey)
                    }) {
                        store?.guides[session.chatKey] = nil
                        state.endStudy()
                    }
                }
                if state.studySession?.courseKey != course.id, let paused = waiting(course.id) {
                    Inset {
                        HStack(spacing: 8) {
                            Image(systemName: "pause.circle")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Pausat pass: \(paused.isLevel ? paused.topic : String(localized: "Dagens pass"))")
                                    .font(.app(13, .semibold)).lineLimit(1)
                                if paused.idle == true {
                                    Text("Pausades efter 15 minuter utan aktivitet.")
                                        .font(.app(11)).foregroundStyle(Paint.muted)
                                }
                            }
                            Spacer(minLength: 8)
                            PillButton(title: "Fortsätt", icon: "play.fill", style: .dark) {
                                state.resumeStudy(paused)
                                state.setStudyTool(.chat, for: paused.courseKey)
                            }
                        }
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
                            StudyTools(courseKey: course.id, store: store)
                        } else {
                            MascotEmpty(pose: .surprised, text: "Studiedatabasen kunde inte öppnas.")
                        }
                    }
                }
                // Nothing typed or shown for one course carries over to the next.
                .id(course.id)
            } else {
                Card { MascotEmpty(pose: .welcoming, text: "Inga kurser än. Lägg till din första med Ny kurs.", size: 110) }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .confirmationDialog(Text("Ta bort \(state.courseToDelete?.name ?? "")?"),
                            isPresented: Binding(get: { state.courseToDelete != nil }, set: { if !$0 { state.courseToDelete = nil } }),
                            presenting: state.courseToDelete) { course in
            Button("Ta bort", role: .destructive) {
                store?.deleteAll(courseKey: course.id)
                state.deleteCourse(course.id)
            }
        } message: { _ in
            Text("Kursens filer, chattar, flashcards, plan och resultat tas bort från Snø. Det går inte att ångra. Dina uppgifter och pluggdagar ligger kvar.")
        }
        // A test that was halfway when the sitting was put aside is there again.
        .onChange(of: state.restoredTest?.test, initial: true) {
            guard let restored = state.restoredTest, let store else { return }
            store.tests[restored.course] = restored.test
            state.restoredTest = nil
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
                    // The rehearsal has no levels to clear, so doing it is what meets the day's goal.
                    if ticks, session.isRehearsal { store.meetGoal(session.courseKey, now: session.startedAt) }
                    store.guides[session.chatKey] = nil
                    if toCards { wantsCards = session }
                    state.endStudy()
                    ending = nil
                }
                .inOwnWindow()
            }
        }
        .sheet(item: $testing) { session in
            if let store { SessionCards(courseKey: session.courseKey, topics: session.topics, topic: session.topic, store: store).inOwnWindow() }
        }
    }
}
