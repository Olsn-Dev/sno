import SwiftUI

struct StudyLoadCard: View {
    @Environment(AppState.self) private var state
    @AppStorage(Hours.key) private var wholeHours = false

    var body: some View {
        let week = Swedish.week(of: .now)
        let hours = week.map { state.classHours(on: $0) }
        let peak = max(1, hours.max() ?? 1)
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Studiebelastning").font(.app(19, .medium))
                    Spacer()
                    CircleButton(icon: "arrow.up.right", label: "Öppna kalendern", size: 34) { state.page = .calendar }
                }
                HStack(spacing: 10) {
                    Text("\(Hours.text(hours.reduce(0, +), whole: wholeHours)) h").font(.app(36, .light)).fixedSize()
                    Text(state.countsLessons ? "schemalagt\nden här veckan" : "bokat\nden här veckan").font(.app(12)).foregroundStyle(Paint.muted)
                }
                StudyTimeButton()
                HStack(alignment: .bottom) {
                    ForEach(week.indices, id: \.self) { index in
                        let today = Swedish.calendar.isDateInToday(week[index])
                        VStack(spacing: 7) {
                            GeometryReader { geo in
                                Capsule()
                                    .fill(today ? Paint.accent : .ink.opacity(hours[index] == peak ? 0.85 : 0.45))
                                    .frame(width: 10, height: max(10, geo.size.height * hours[index] / peak))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            }
                            Circle().fill(Paint.ink.opacity(hours[index] > 0 ? 1 : 0.2)).frame(width: 6, height: 6)
                            Text(verbatim: Swedish.string(week[index], .dateTime.weekday(.narrow))).font(.app(11))
                        }
                    }
                }
            }
        }
    }
}

/// The week's study time. Click it to see each course.
private struct StudyTimeButton: View {
    @Environment(AppState.self) private var state
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "timer")
                Text("Pluggat den här veckan: \(FocusTimeLine.text(state.studyWeek()))")
                Image(systemName: "chevron.right").font(.icon(9, .semibold))
            }
            .font(.app(12, .medium))
            .lineLimit(1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Visa pluggtiden för varje kurs")
        .popover(isPresented: $shown) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Pluggtid per kurs").font(.app(14, .semibold))
                if state.courses.isEmpty {
                    Text("Inga kurser än").font(.app(12)).foregroundStyle(Paint.muted)
                } else {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 7) {
                        GridRow {
                            Text("Kurs")
                            Text("Veckan").gridColumnAlignment(.trailing)
                            Text("Totalt").gridColumnAlignment(.trailing)
                        }
                        .font(.app(11)).foregroundStyle(Paint.muted)
                        ForEach(state.courses) { course in
                            let time = state.focusEntries.time(for: course.id)
                            GridRow {
                                Text(verbatim: course.name).lineLimit(1).frame(maxWidth: 200, alignment: .leading)
                                Text(verbatim: FocusTimeLine.text(time.week))
                                Text(verbatim: FocusTimeLine.text(time.total))
                            }
                            .font(.app(12)).monospacedDigit()
                        }
                    }
                }
            }
            .padding(14)
            .inOwnWindow()
            .foregroundStyle(Paint.ink)
            .background(Paint.panel)
        }
    }
}

struct StatusSplitCard: View {
    @Environment(AppState.self) private var state

    private func share(_ status: Assignment.Status) -> Double {
        let all = state.courses.flatMap(\.assignments)
        return Double(all.filter { $0.status == status }.count) / Double(max(1, all.count))
    }

    var body: some View {
        let open: Double = share(.notStarted)
        let sent: Double = share(.submitted)
        let graded: Double = share(.graded)
        let done: Double = sent + graded
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Inlämningar").font(.app(18, .medium))
                Spacer()
                Text(done, format: .percent.precision(.fractionLength(0))).font(.app(32, .light))
            }
            GeometryReader { geo in
                let width: CGFloat = geo.size.width - 12
                HStack(spacing: 6) {
                    segment("Att göra", open, width * open, .onAccent) { Rectangle().fill(Paint.accent) }
                    segment("Skickat", sent, width * sent, .onStrong) { Rectangle().fill(Paint.strong) }
                    segment("Klart", graded, width * graded, .ink) { Hatch() }
                }
            }
        }
        .padding(.horizontal, 6)
    }

    private func segment(_ title: LocalizedStringKey, _ share: Double, _ width: CGFloat, _ text: Paint,
                         @ViewBuilder fill: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(share, format: .percent.precision(.fractionLength(0))).font(.app(11)).foregroundStyle(Paint.ink)
            Text(title).font(.app(12, .medium)).lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(text)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .background(fill())
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .frame(width: max(0, width))
    }
}

struct TodayTasksCard: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    private var levelsWaiting: Bool {
        guard let store else { return false }
        return state.plannedCourses(store).contains { course in
            !store.isDone(course.key, .now)
                && store.today(course.key, exam: course.exam).map { !$0.topics.isEmpty } == true
        }
    }

    private func when(_ task: TaskItem) -> String? {
        guard let due = task.due else { return String(localized: "Inget datum") }
        if !task.isDue(on: .now) { return String(localized: "Försenad") }
        return task.isAllDay ? nil : Swedish.time(due)
    }

    var body: some View {
        let today = state.tasks.filter { $0.isDue(on: .now) }.sorted(by: TaskItem.byDue)
        // Also open tasks that are late or have no date, so that nothing from TickTick is out of sight.
        let listed = state.tasks.filter { !$0.done && ($0.due == nil || $0.isOverdue(at: .now) && !$0.isDue(on: .now)) }
            .sorted(by: TaskItem.byDue)
        Card(dark: true, padding: 20) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Dagens uppgifter").font(.app(19, .medium))
                    Spacer()
                    Text(verbatim: "\(today.filter(\.done).count)/\(today.count)").font(.app(30, .light)).foregroundStyle(Paint.accentOnStrong)
                }
                .padding(.bottom, 8)
                ScrollView {
                    VStack(spacing: 4) {
                        if listed.isEmpty, today.allSatisfy(\.done) {
                            // With levels still waiting, only the tasks are done.
                            MascotEmpty(pose: .cheering, text: levelsWaiting ? "Inga uppgifter i dag." : "Allt klart för i dag!",
                                        size: 72, paint: .onStrong)
                        }
                        ForEach(today + listed) { task in
                            HStack(spacing: 12) {
                                EmblemView(badge: state.badge(for: task), size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(task.title).font(.app(13, .medium)).strikethrough(task.done).lineLimit(2)
                                    Text(verbatim: [when(task), task.tag].compactMap(\.self).joined(separator: " · "))
                                        .font(.app(11)).opacity(0.5)
                                }
                                Spacer(minLength: 4)
                                CheckCircle(done: task.done, onDark: true) { state.toggleTask(task.id) }
                            }
                            .frame(minHeight: 52)
                            .opacity(task.done ? 0.6 : 1)
                        }
                    }
                }
                Button { state.overlay = .newTask } label: {
                    Label("Lägg till uppgift", systemImage: "plus")
                        .font(.app(13, .medium))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Paint.onStrong.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct AccordionCard: View {
    private enum Section: String { case today, courses, deadlines, none }
    @Environment(AppState.self) private var state
    @Environment(\.motionDisabled) private var motionDisabled
    @Environment(StudyStore.self) private var store: StudyStore?

    private var todays: [TodayStudy] {
        guard let store else { return [] }
        return state.courses.compactMap {
            store.today($0.id, exam: state.examDate(for: $0.id, chosen: store.study($0.id).examDate))
        }
    }

    private struct Row {
        let title: String
        let detail: String
        var badge: Emblem?
        /// What is left to do in a course.
        var tasks: [TaskItem] = []
        /// Set for a deadline that the student can tick off here.
        var deadline: String?
    }

    private var upcoming: [Row] {
        var open: [(course: String, item: Assignment)] = []
        for course in state.courses {
            for item in course.assignments where item.status == .notStarted {
                open.append((course.name, item))
            }
        }
        open.sort { $0.item.due < $1.item.due }
        return open.map { entry in
            let day: String = Swedish.string(entry.item.due, .dateTime.day().month(.abbreviated))
            return Row(title: entry.item.title, detail: "\(entry.course) · \(day)",
                       badge: state.courses.first { $0.name == entry.course }.map(state.badge(for:)))
        }
    }

    private var upcomingTasks: [Row] {
        func day(_ date: Date) -> String { Swedish.string(date, .dateTime.day().month(.abbreviated)) }
        let tasks = state.tasks.filter { !$0.done }.map { task in
            (due: task.due, row: Row(title: task.title, detail: [task.tag, task.due.map(day)].compactMap(\.self).joined(separator: " · "),
                                     badge: state.badge(for: task)))
        }
        let deadlines = state.feedEvents.filter { $0.end > .now && !state.isHandedIn($0) }.compactMap { event in
            event.deadline.map { (due: Optional($0), row: Row(title: event.title, detail: day($0), deadline: event.id)) }
        }
        return (tasks + deadlines).sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }.map(\.row)
    }

    var body: some View {
        // Worked out once, since it builds every course's plan.
        let todays = todays
        let todayRows = todays.map { item -> (item: TodayStudy, levels: [TodayLevel]) in
            guard let store, !item.isRehearsal else { return (item, []) }
            let exam = state.examDate(for: item.courseKey, chosen: store.study(item.courseKey).examDate)
            return (item, store.todayLevels(item, exam: exam))
        }
        let levels = todayRows.flatMap(\.levels)
        let goal: (cleared: Int, all: Int)? = levels.isEmpty ? nil : (levels.count(where: \.cleared), levels.count)
        // Until the student picks one: today's study when there is some, otherwise the courses.
        // "So it goes" already shows the courses, when there is a study database to count from.
        let listsCourses = store == nil || state.courses.isEmpty
        let open = state.dashboardSection.flatMap(Section.init) ?? (todays.isEmpty && listsCourses ? .courses : .today)
        Card {
            VStack(spacing: 4) {
                header("Att plugga idag", .today, open: open, goal: goal)
                if open == .today {
                    TodayStudyRows(rows: todayRows)
                }
                if listsCourses {
                    Divider()
                    header("Aktiva kurser", .courses, open: open)
                    if open == .courses {
                        rows(state.courses.map { course in
                            Row(title: course.name, detail: course.code, badge: state.badge(for: course),
                                tasks: state.tasks(for: course).filter { !$0.done })
                        }, icon: "book.closed")
                    }
                }
                Divider()
                header(state.hasCourseData ? "Kommande inlämningar" : "Kommande uppgifter", .deadlines, open: open)
                if open == .deadlines {
                    rows(state.hasCourseData ? upcoming : upcomingTasks, icon: "doc.text")
                }
                Spacer(minLength: 0)
            }
        }
        // So that a day nobody ticked off can be noticed later.
        .task(id: state.courses.map(\.id)) {
            guard let store else { return }
            for course in state.courses {
                store.logPlan(course.id, exam: state.examDate(for: course.id, chosen: store.study(course.id).examDate))
            }
        }
    }

    private func header(_ title: LocalizedStringKey, _ section: Section, open: Section?,
                        goal: (cleared: Int, all: Int)? = nil) -> some View {
        Button {
            withAnimation(motionDisabled ? nil : .snappy) { state.dashboardSection = (open == section ? Section.none : section).rawValue }
        } label: {
            HStack(spacing: 10) {
                Circle().fill(open == section ? Paint.accent : .ink.opacity(0.4)).frame(width: 9, height: 9)
                Text(title).font(.app(14, .medium))
                Spacer()
                if let goal {
                    // Today's goal: the levels cleared of those planned.
                    ZStack {
                        Circle().stroke(Paint.ink.opacity(0.15), lineWidth: 3)
                        Circle().trim(from: 0, to: Double(goal.cleared) / Double(goal.all))
                            .stroke(Paint.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 13, height: 13)
                    .accessibilityHidden(true)
                    Text("\(goal.cleared) av \(goal.all)")
                        .font(.app(11, .semibold)).foregroundStyle(Paint.muted)
                        .accessibilityLabel(Text("\(goal.cleared) av \(goal.all) nivåer i dag"))
                }
                Image(systemName: open == section ? "chevron.up" : "chevron.down").font(.icon(11))
            }
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func rows(_ items: [Row], icon: String) -> some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(items.indices, id: \.self) { index in
                    HStack(alignment: .top, spacing: 12) {
                        if let badge = items[index].badge {
                            EmblemView(badge: badge, size: 40)
                        } else {
                            Image(systemName: icon)
                                .foregroundStyle(Paint.accentOnStrong)
                                .frame(width: 40, height: 40)
                                .background(Paint.strong, in: RoundedRectangle(cornerRadius: 13))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(items[index].title).font(.app(13, .medium)).lineLimit(1)
                            Text(items[index].detail).font(.app(11)).foregroundStyle(Paint.muted).lineLimit(1)
                            ForEach(items[index].tasks.prefix(3)) { task in
                                HStack(spacing: 6) {
                                    CheckCircle(done: task.done) { state.toggleTask(task.id) }
                                    Text(verbatim: task.title).font(.app(12)).lineLimit(1)
                                    Spacer(minLength: 4)
                                    if let due = task.due {
                                        Text(verbatim: Swedish.string(due, .dateTime.day().month(.abbreviated)))
                                            .font(.app(11))
                                            .foregroundStyle(task.isOverdue(at: .now) ? Paint.warning : Paint.muted)
                                    }
                                }
                            }
                            if items[index].tasks.count > 3 {
                                Text("\(items[index].tasks.count - 3) till under Kurser").font(.app(11)).foregroundStyle(Paint.muted)
                            }
                        }
                        Spacer(minLength: 0)
                        if let deadline = items[index].deadline {
                            CheckCircle(done: false) { state.setHandedIn(deadline, true) }
                                .help("Markera som inlämnad. Ångra genom att klicka på den i kalendern.")
                                .accessibilityLabel("Markera som inlämnad")
                        }
                    }
                }
            }
        }
    }
}

struct MiniWeekCard: View {
    @Environment(AppState.self) private var state
    @State private var offset = 0
    @State private var direction = 1
    @Environment(\.motionDisabled) private var motionDisabled

    private func turn(_ step: Int) {
        guard step != 0 else { return }
        direction = step
        Task { @MainActor in
            withAnimation(motionDisabled ? nil : .smooth(duration: 0.35)) { offset += step }
        }
    }

    private func days(_ week: [Date], lines: Int) -> some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(week, id: \.self) { day in
                VStack(spacing: 6) {
                    DayHeader(day: day)
                    ForEach(state.events(on: day).prefix(3)) { event in
                        EventBlock(event: event, compact: true, lines: lines).frame(height: lines == 1 ? 52 : 70)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func header(_ month: String?) -> some View {
        HStack(spacing: 6) {
            PillButton(title: "Förra veckan") { turn(-1) }
            Spacer(minLength: 4)
            if let month {
                Text(verbatim: month)
                    .font(.app(15, .medium)).fixedSize()
                Spacer(minLength: 4)
            }
            if offset != 0 { PillButton(title: "Denna vecka", style: .dark) { turn(-offset) } }
            PillButton(title: "Nästa vecka") { turn(1) }
        }
    }

    var body: some View {
        let anchor = Swedish.calendar.date(byAdding: .weekOfYear, value: offset, to: .now)!
        let week = Swedish.week(of: anchor)
        Card(padding: 20) {
            VStack(spacing: 12) {
                // In a narrow card the month is written shorter, and makes way last.
                ViewThatFits(in: .horizontal) {
                    header(Swedish.months(of: week))
                    header(Swedish.months(of: week, short: true))
                    header(nil)
                }
                ZStack {
                // Titles get two lines when the card is high enough for them.
                ViewThatFits(in: .vertical) {
                    days(week, lines: 2)
                    days(week, lines: 1)
                }
                .id(offset).transition(.week(direction))
                }
                .clipped()
            }
        }
        .swipesWeeks(turn)
    }
}

/// Takes the place of course progress until there is something real to measure it by.
struct MailNeedsCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let waiting = state.mails.filter { MailFilter.isCalm($0) }.sorted { $0.date > $1.date }
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Väntar på dig").font(.app(19, .medium))
                    Spacer()
                    CircleButton(icon: "arrow.up.right", label: "Öppna inkorgen", size: 34) { state.page = .inbox }
                }
                if waiting.isEmpty {
                    MascotEmpty(pose: state.mailConnected ? .sleeping : .welcoming,
                                text: state.mailConnected ? "Inga mejl behöver dig." : "Koppla Mail under Inställningar.", size: 80)
                        .frame(maxWidth: .infinity)
                }
                ForEach(waiting.prefix(4)) { mail in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(mail.subject).font(.app(13, .semibold)).lineLimit(1)
                        Text(mail.sender).font(.app(11)).foregroundStyle(Paint.muted).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// The mail that needs the student, in the small box once the courses have taken the larger one.
struct MailBriefCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let waiting = state.mails.filter { MailFilter.isCalm($0) }.sorted { $0.date > $1.date }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Väntar på dig").font(.app(18, .medium))
                Spacer()
                CircleButton(icon: "arrow.up.right", label: "Öppna inkorgen", size: 26) { state.page = .inbox }
            }
            if waiting.isEmpty {
                Text("Inga mejl behöver dig.").font(.app(12)).foregroundStyle(Paint.muted)
            }
            ForEach(waiting.prefix(2)) { mail in
                HStack {
                    Text(mail.subject).font(.app(13, .medium)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(mail.sender).font(.app(11)).foregroundStyle(Paint.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }
}

/// Takes the place of the submission statistics, which only the examples have.
struct NextEventsCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let next = state.events.filter { $0.end > .now && !state.isHandedIn($0) }.sorted { $0.start < $1.start }.prefix(2)
        VStack(alignment: .leading, spacing: 8) {
            Text("Närmast").font(.app(18, .medium))
            if next.isEmpty {
                Text(state.calendarConnected || state.feed != nil ? "Inget inbokat framöver." : "Koppla kalendern under Inställningar.")
                    .font(.app(12)).foregroundStyle(Paint.muted)
            }
            ForEach(next) { event in
                HStack {
                    Text(event.title).font(.app(13, .medium)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(verbatim: event.allDay ? Swedish.string(event.start, .dateTime.weekday(.abbreviated)) : Swedish.string(event.deadline ?? event.start, .dateTime.weekday(.abbreviated).hour().minute()))
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }
}
