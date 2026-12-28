import SwiftUI

struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageHeader(title: Text("Hej, \(state.userName)"),
                       subtitle: state.hasCourseData
                        ? Text("Deadlines i veckan: \(state.deadlinesThisWeek). Vi tar en i taget.")
                        : Text("Uppgifter i dag: \(state.tasks.filter { !$0.done && $0.isDue(on: .now) }.count). Vi tar en i taget."),
                       aside: AnyView(RankCard())) {
                StartStudyButton()
                ReviewButton()
                if !state.courses.isEmpty { TellSnowButton() }
                PillButton(title: "Ny uppgift", icon: "plus", style: .dark) { state.overlay = .newTask }
            }
            // The rank card grows over what is below.
            .zIndex(1)
            PlacedMissed()
            KPIRow().entrance(0)
            HStack(alignment: .top, spacing: 18) {
                Grid(horizontalSpacing: 18, verticalSpacing: 18) {
                    GridRow {
                        Group {
                            if state.courses.isEmpty { MailNeedsCard() } else { CourseStandingCard() }
                        }
                        .entrance(1)
                        StudyLoadCard().entrance(2)
                        FocusTimerCard().entrance(3)
                    }
                    .frame(minHeight: 236, maxHeight: .infinity)
                    GridRow {
                        AccordionCard().entrance(4)
                        MiniWeekCard().entrance(5).gridCellColumns(2)
                    }
                    .frame(minHeight: 236, maxHeight: .infinity)
                }
                VStack(spacing: 14) {
                    Group {
                        if state.hasCourseData {
                            StatusSplitCard()
                        } else if !state.courses.isEmpty && state.mailConnected {
                            MailBriefCard()
                        } else {
                            NextEventsCard()
                        }
                    }
                    .frame(height: 128)
                    TodayTasksCard()
                }
                .padding(16)
                .frame(minWidth: 280, idealWidth: 370, maxWidth: 370, maxHeight: .infinity)
                .frost()
                .entrance(6)
            }
        }
    }
}

/// Gives missed levels new days, and says so.
private struct PlacedMissed: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    var body: some View {
        if let store {
            let courses = state.plannedCourses(store)
            Group {
                if !store.placements.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "arrow.turn.down.right").foregroundStyle(Paint.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(store.placements.prefix(3).enumerated()), id: \.offset) { _, placed in
                                Text("\(placed.topic) (\(placed.course)) ligger nu på \(Swedish.string(placed.date, .dateTime.weekday(.wide).day().month()))")
                            }
                            if store.placements.count > 3 {
                                Text("+ \(store.placements.count - 3) till").foregroundStyle(Paint.muted)
                            }
                        }
                        .font(.app(12))
                        Spacer(minLength: 8)
                        PillButton(title: "Ångra", icon: "arrow.uturn.backward") { store.undoPlacements() }
                        PillButton(title: "Okej") { store.forgetPlacements() }
                    }
                    .padding(12)
                    .frost()
                } else {
                    Color.clear.frame(height: 0).padding(.bottom, -20)
                }
            }
            // Again when a course or an exam date arrives, and on a new day.
            .task(id: courses.map { "\($0.key)|\($0.exam?.timeIntervalSince1970 ?? 0)" }.joined()
                  + "\(Swedish.calendar.startOfDay(for: .now).timeIntervalSince1970)") {
                store.placeAllMissed(courses)
            }
        }
    }
}

/// The cards waiting today, over all courses. It opens the course with the most of them.
private struct ReviewButton: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    var body: some View {
        if let store {
            let due = state.courses.map { (course: $0.id, count: store.study($0.id).dueCards().count) }
            let total = due.reduce(0) { $0 + $1.count }
            if total > 0, let most = due.max(by: { $0.count < $1.count }) {
                PillButton(title: "Repetera kort (\(total))", icon: "rectangle.on.rectangle") {
                    state.selectedCourse = most.course
                    state.cardTopics[most.course] = nil
                    state.setStudyTool(.cards, for: most.course)
                    state.page = .courses
                }
            }
        }
    }
}

private struct KPIRow: View {
    @Environment(AppState.self) private var state
    @AppStorage(Hours.key) private var wholeHours = false

    var body: some View {
        let assignments = state.courses.flatMap(\.assignments)
        let total = Double(max(1, assignments.count))
        let share = { (status: Assignment.Status) in Double(assignments.filter { $0.status == status }.count) / total }
        let done = Double(state.tasks.filter(\.done).count) / Double(max(1, state.tasks.count))
        HStack(alignment: .bottom, spacing: 12) {
            if state.hasCourseData {
                pill("Att göra", share(.notStarted), width: 150) { Rectangle().fill(Paint.strong) }.foregroundStyle(Paint.onStrong)
                pill("Inlämnat", share(.submitted), width: 140) { Rectangle().fill(Paint.accent) }.foregroundStyle(Paint.onAccent)
            }
            pill("Klara uppgifter", done, width: state.hasCourseData ? nil : 240) { Hatch() }
            if state.hasCourseData {
                pill("Betygsatt", share(.graded), width: 130) { Color.clear }
            }
            Spacer(minLength: 16)
            if state.hasCourseData {
                number(Text(state.deadlinesThisWeek, format: .number), "Deadlines i veckan", "flag")
            } else {
                number(Text(state.tasks.filter { $0.isOverdue(at: .now) }.count, format: .number), "Försenade", "flag")
            }
            number(Text(state.openTaskCount, format: .number), "Öppna uppgifter", "checklist")
            number(Text("\(Hours.text(state.classHours(on: .now), whole: wholeHours)) h"), state.countsLessons ? "Lektioner i dag" : "Bokat i dag", "clock")
        }
    }

    private func pill(_ title: LocalizedStringKey, _ value: Double, width: CGFloat?,
                      @ViewBuilder fill: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.app(12, .medium)).foregroundStyle(Paint.ink)
            Text(value, format: .percent.precision(.fractionLength(0)))
                .font(.app(13, .medium))
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(fill())
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Paint.ink.opacity(0.18)))
        }
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
    }

    private func number(_ value: Text, _ label: LocalizedStringKey, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 12))
                    .frame(width: 28, height: 28)
                    .background(Paint.surface.opacity(0.8), in: Circle())
                    .overlay(Circle().strokeBorder(Paint.line))
                value.font(.app(48, .light)).fixedSize()
            }
            Text(label).font(.app(12)).foregroundStyle(Paint.muted).padding(.leading, 6)
        }
    }
}
