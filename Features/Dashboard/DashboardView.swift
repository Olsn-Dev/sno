import SwiftUI

struct DashboardView: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    private func todayLevels(_ store: StudyStore) -> [(course: PlanTalk.Course, level: TodayLevel)] {
        // The nearest exam first, so that "next" is the most urgent one.
        state.plannedCourses(store).sorted { ($0.exam ?? .distantFuture) < ($1.exam ?? .distantFuture) }.flatMap { course -> [(course: PlanTalk.Course, level: TodayLevel)] in
            guard let today = store.today(course.key, exam: course.exam), !today.isRehearsal else { return [] }
            return store.todayLevels(today, exam: course.exam).map { (course, $0) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageHeader(title: Text("Hej, \(state.userName)"),
                       subtitle: state.hasCourseData
                        ? Text("Deadlines i veckan: \(state.deadlinesThisWeek). Vi tar en i taget.")
                        : Text("Uppgifter i dag: \(state.tasks.filter { !$0.done && $0.isDue(on: .now) }.count). Vi tar en i taget."),
                       aside: AnyView(RankCard()), keepsTitle: true) {
                WrappingRow {
                    StartStudyButton()
                    ReviewButton()
                    if !state.courses.isEmpty { TellSnowButton() }
                    EndDayButton()
                    PillButton(title: "Ny uppgift", icon: "plus", style: .dark) { state.overlay = .newTask }
                }
            }
            // The rank card grows over what is below.
            .zIndex(1)
            PlacedMissed()
            if let store { PlanNotices(store: store, courses: state.plannedCourses(store)) }
            // With levels to do today they come first. The counts of tasks say less than the cards below.
            if let store, !state.hasCourseData, !todayLevels(store).isEmpty {
                TodayBar(store: store, levels: todayLevels(store)).entrance(0)
            } else {
                KPIRow().entrance(0)
            }
            GeometryReader { space in
                cards(narrow: space.size.width < Self.narrow)
            }
        }
    }

    /// Below this the three columns get too thin to read, so there are two and the page scrolls.
    static let narrow: CGFloat = 1150

    private func cards(narrow: Bool) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Grid(horizontalSpacing: 18, verticalSpacing: 18) {
                if narrow {
                    row { standing; StudyLoadCard().entrance(2) }
                    row { FocusTimerCard().entrance(3); AccordionCard().entrance(4) }
                    row { MiniWeekCard().entrance(5).gridCellColumns(2) }
                } else {
                    row { standing; StudyLoadCard().entrance(2); FocusTimerCard().entrance(3) }
                    row { AccordionCard().entrance(4); MiniWeekCard().entrance(5).gridCellColumns(2) }
                }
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
            .frame(minWidth: 280, idealWidth: narrow ? 280 : 370, maxWidth: narrow ? 280 : 370, maxHeight: .infinity)
            .frost()
            .entrance(6)
        }
    }

    private func row(@ViewBuilder _ content: () -> some View) -> some View {
        GridRow { content() }.frame(minHeight: 236, maxHeight: .infinity)
    }

    private var standing: some View {
        Group {
            if state.courses.isEmpty { MailNeedsCard() } else { CourseStandingCard() }
        }
        .entrance(1)
    }
}

/// A row of buttons that goes on to a new line, against the right edge, instead of squeezing them.
private struct WrappingRow: Layout {
    var spacing: CGFloat = 12

    private func lines(_ subviews: Subviews, width: CGFloat) -> [[(view: LayoutSubview, size: CGSize)]] {
        var lines: [[(view: LayoutSubview, size: CGSize)]] = [[]]
        var used: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if !lines[lines.count - 1].isEmpty, used + spacing + size.width > width {
                lines.append([])
                used = 0
            }
            used += (lines[lines.count - 1].isEmpty ? 0 : spacing) + size.width
            lines[lines.count - 1].append((view, size))
        }
        return lines
    }

    private func width(of line: [(view: LayoutSubview, size: CGSize)]) -> CGFloat {
        line.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(0, line.count - 1))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(subviews, width: proposal.width ?? .infinity)
        let heights = lines.map { $0.map(\.size.height).max() ?? 0 }
        return CGSize(width: lines.map(width).max() ?? 0,
                      height: heights.reduce(0, +) + spacing * CGFloat(max(0, lines.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, width: bounds.width) {
            let height = line.map(\.size.height).max() ?? 0
            var x = bounds.maxX - width(of: line)
            for item in line {
                item.view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += height + spacing
        }
    }
}

/// For when there will be no more studying today.
private struct EndDayButton: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    var body: some View {
        if let store {
            let courses = state.plannedCourses(store)
            if store.canEndDay(courses) {
                PillButton(title: "Klar för idag", icon: "moon") { store.endDay(courses) }
                    .help("Flyttar det du inte har hunnit till andra dagar. Det du har klarat ligger kvar.")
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
                if !store.placements.isEmpty || !store.placementsBefore.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "arrow.turn.down.right").foregroundStyle(Paint.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(store.placements.prefix(3).enumerated()), id: \.offset) { _, placed in
                                Text("\(placed.topic) (\(placed.course)) ligger nu på \(Swedish.string(placed.date, .dateTime.weekday(.wide).day().month()))")
                            }
                            if store.placements.isEmpty {
                                Text("Dagen är avslutad. Resten ligger kvar i planen.")
                            }
                            if store.placements.count > 3 {
                                Text("+ \(store.placements.count - 3) till").foregroundStyle(Paint.muted)
                            }
                        }
                        .font(.app(12))
                        Spacer(minLength: 8)
                        if store.canUndoPlacements {
                            PillButton(title: "Ångra", icon: "arrow.uturn.backward") { store.undoPlacements() }
                        }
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
