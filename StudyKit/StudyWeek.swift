import SwiftUI

/// One thing in the study calendar.
struct StudyWeekItem: Identifiable, Equatable {
    enum Kind: Equatable { case level, rehearsal, exam, handIn, cards }
    enum Status: Equatable { case planned, cleared, missed }

    let id: String
    let kind: Kind
    let title: String
    /// Nil for a hand-in that does not belong to a course in Snø.
    let course: String?
    let courseName: String
    var status = Status.planned
    /// Cleared before, and gone through again.
    var isRepeat = false
}

extension StudyStore {
    /// Levels that are left and have no day: there is no exam date, or there are more than there is time for.
    func levelsWithoutDay(_ course: PlanTalk.Course, now: Date = .now) -> [String] {
        if let exam = course.exam, exam < Swedish.calendar.startOfDay(for: now) { return [] }
        let planned = Set((plan(for: course.key, exam: course.exam, now: now).flatMap(\.topics)
            + (today(course.key, exam: course.exam, now: now)?.topics ?? [])).map { $0.lowercased() })
        return levels(for: course.key, exam: course.exam, now: now)
            .filter { !isPassed(course.key, $0) && !planned.contains($0.lowercased()) }
    }

    /// What a course has on a day: what became of it on the days before, and what the plan says from today on.
    func studyItems(_ course: PlanTalk.Course, on date: Date, now: Date = .now) -> [StudyWeekItem] {
        let calendar = Swedish.calendar
        let day = calendar.startOfDay(for: date), today = calendar.startOfDay(for: now)
        let study = study(course.key)
        func item(_ kind: StudyWeekItem.Kind, _ title: String, _ status: StudyWeekItem.Status = .planned,
                  isRepeat: Bool = false) -> StudyWeekItem {
            StudyWeekItem(id: "\(course.key)|\(kind)|\(title)|\(day.timeIntervalSince1970)", kind: kind, title: title,
                          course: course.key, courseName: course.name, status: status, isRepeat: isRepeat)
        }
        func clearedThen(_ topic: String) -> Bool {
            study.passed[topic.lowercased()].map { calendar.isDate($0, inSameDayAs: day) } ?? false
        }
        var items: [StudyWeekItem] = []
        if day < today {
            if let log = study.days.first(where: { $0.date == day }) {
                items = log.topics.compactMap { topic in
                    if clearedThen(topic) { return nil }
                    // A sitting ticks off the day without clearing its levels. Only a repetition, or what the
                    // student has ticked off, is done without a test that day.
                    let repeated = study.passed[topic.lowercased()].map { $0 < day } ?? false
                    if log.done, repeated || log.byHand == true { return item(.level, topic, .cleared) }
                    // Moved, let go or cleared on a later day, where it is shown instead.
                    if log.movedTo != nil || log.dropped == true || isPassed(course.key, topic)
                        || study.plan.fixed.contains(where: { $0.key > day && $0.value.contains(topic) }) { return nil }
                    return item(.level, topic, .missed)
                }
            }
        } else if day == today {
            if let planned = self.today(course.key, exam: course.exam, now: now) {
                if planned.isRehearsal {
                    items = [item(.rehearsal, String(localized: "Generalrepetition"), planned.done ? .cleared : .planned)]
                } else {
                    items = todayLevels(planned, exam: course.exam, now: now).filter { !$0.cleared }
                        .map { item(.level, $0.topic, isRepeat: $0.isRepeat) }
                }
            }
        } else if let planned = plan(for: course.key, exam: course.exam, now: now).first(where: { $0.date == day }) {
            items = planned.isRehearsal ? [item(.rehearsal, String(localized: "Generalrepetition"))]
                : planned.topics.map { item(.level, $0, isRepeat: isPassed(course.key, $0)) }
        }
        // Every level cleared that day, also those that were not planned for it.
        if day <= today {
            let names = levels(for: course.key, exam: course.exam, now: now)
            items = names.filter(clearedThen).map { item(.level, $0, .cleared) } + items
        }
        // Today also has the flashcards that were due before it.
        if day >= today, let next = calendar.date(byAdding: .day, value: 1, to: day) {
            let due = study.cards.count { $0.due < next && (day == today || $0.due >= day) }
            if due > 0 { items.append(item(.cards, String(localized: "Flashcards att repetera: \(due)"))) }
        }
        if let exam = course.exam, calendar.isDate(exam, inSameDayAs: day) {
            items.insert(item(.exam, String(localized: "Tenta")), at: 0)
        }
        // The same topic can stand twice on a day of a short plan.
        var seen: Set<String> = []
        return items.filter { seen.insert($0.id).inserted }
    }

    /// The plan of a course from today to its exam, without the days that have nothing. Empty without an exam ahead.
    func planAhead(_ course: PlanTalk.Course, now: Date = .now) -> [(date: Date, items: [StudyWeekItem])] {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        guard let exam = course.exam.map(calendar.startOfDay(for:)), exam >= today else { return [] }
        let days = Set([today, exam] + plan(for: course.key, exam: course.exam, now: now).map { calendar.startOfDay(for: $0.date) })
        return days.sorted().map { ($0, studyItems(course, on: $0, now: now)) }.filter { !$0.items.isEmpty }
    }

    /// About how long the levels that are left take, in minutes.
    func minutesLeft(_ items: [StudyWeekItem]) -> Int {
        items.filter { $0.status == .planned && ($0.kind == .level || $0.kind == .rehearsal) }.reduce(0) { sum, item in
            let latest = study(item.course ?? "").levelMinutes.suffix(3)
            return sum + (item.kind == .rehearsal || latest.isEmpty ? StudyPlan.minutesPerSession
                          : latest.reduce(0, +) / latest.count)
        }
    }
}

extension AppState {
    /// A day in the study calendar, over all courses, with what is to be handed in.
    func studyWeekItems(on day: Date, store: StudyStore, now: Date = .now) -> [StudyWeekItem] {
        let calendar = Swedish.calendar
        let handIns = events(on: day).filter { event in event.deadline.map { calendar.isDate($0, inSameDayAs: day) } ?? false }
            .map { StudyWeekItem(id: $0.id, kind: .handIn, title: $0.title, course: nil, courseName: $0.calendarName,
                                 status: isHandedIn($0) ? .cleared : .planned) }
        let assignments = courses.flatMap { course in
            course.assignments.filter { calendar.isDate($0.due, inSameDayAs: day) }.map {
                StudyWeekItem(id: "\(course.id)|\($0.id)", kind: .handIn, title: $0.title, course: course.id,
                              courseName: course.name, status: $0.status == .notStarted ? .planned : .cleared)
            }
        }
        let studied = plannedCourses(store).flatMap { store.studyItems($0, on: day, now: now) }
        return studied.filter { $0.kind == .exam } + handIns + assignments + studied.filter { $0.kind != .exam }
    }
}

/// The week's study in all courses, day by day.
struct StudyWeekView: View {
    @Environment(AppState.self) private var state
    let store: StudyStore
    @State private var offset = 0
    @State private var showsPlan = false
    @State private var moved: LevelMove?
    @State private var refused = false
    /// The day a level is held over.
    @State private var target: Date?

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                if showsPlan { plan } else { week }
            }
        }
    }

    private var modePicker: some View {
        CapsulePicker(options: [false, true], selection: $showsPlan) { Text($0 ? "Hela planen" : "Vecka") }
    }

    @ViewBuilder private var plan: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Planen fram till tentan").font(.app(20, .medium))
                Text("Snøs plan för varje kurs, dag för dag.").font(.app(12)).foregroundStyle(Paint.muted)
            }
            Spacer()
            modePicker
        }
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 14, alignment: .top)], spacing: 14) {
                // The nearest exam first, and courses without one last.
                ForEach(state.plannedCourses(store).sorted { ($0.exam ?? .distantFuture) < ($1.exam ?? .distantFuture) }, id: \.key) {
                    CoursePlanCard(course: $0, store: store)
                }
            }
        }
        .scrollIndicators(.never)
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder private var week: some View {
        let week = Swedish.week(of: Swedish.calendar.date(byAdding: .weekOfYear, value: offset, to: .now) ?? .now)
        let days = week.map { (date: $0, items: state.studyWeekItems(on: $0, store: store)) }
        let all = days.flatMap(\.items)
        let levels = all.filter { $0.kind == .level }
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Vecka \(Swedish.calendar.component(.weekOfYear, from: week[0]))").font(.app(20, .medium))
                Text("\(levels.count { $0.status == .cleared }) av \(levels.count) nivåer klara · ungefär \(FocusTimeLine.text(store.minutesLeft(all) * 60)) kvar")
                    .font(.app(12)).foregroundStyle(Paint.muted)
            }
            Spacer()
            modePicker
            if offset != 0 { PillButton(title: "Den här veckan") { offset = 0 } }
            CircleButton(icon: "chevron.left", label: "Förra veckan", size: 36) { offset -= 1 }
            CircleButton(icon: "chevron.right", label: "Nästa vecka", size: 36) { offset += 1 }
        }
        HStack(alignment: .top, spacing: 10) {
            ForEach(days, id: \.date) { day in
                column(day.date, day.items)
                    .dropDestination(for: String.self) { ids, _ in
                        // Only what was picked up here. Other text that is dropped is none of it.
                        guard let found = days.lazy.compactMap({ day in
                            day.items.first { ids.contains($0.id) }.map { (item: $0, from: day.date) }
                        }).first else { return false }
                        return move(found.item, from: found.from, to: day.date)
                    } isTargeted: { over in
                        if over { target = day.date } else if target == day.date { target = nil }
                    }
            }
        }
        .frame(maxHeight: .infinity)
        if offset >= 0 { withoutDay }
        footer
    }

    @ViewBuilder private var footer: some View {
        if refused {
            Label("Nivån går inte att flytta dit. Välj en dag från i dag till dagen före generalrepetitionen.",
                  systemImage: "exclamationmark.triangle")
                .font(.app(12)).foregroundStyle(Paint.warning)
        } else if let moved {
            HStack(spacing: 10) {
                Label("\(moved.topic) ligger nu på \(Swedish.string(moved.to, .dateTime.weekday(.wide).day().month(.wide))).",
                      systemImage: "checkmark")
                    .font(.app(12))
                if store.canUndo(moved) {
                    PillButton(title: "Ångra", icon: "arrow.uturn.backward") {
                        store.undo(moved)
                        self.moved = nil
                    }
                }
            }
        } else {
            Text("Dra en nivå till en annan dag, eller högerklicka på den, för att flytta den. Planen ändras också när du klarar eller missar nivåer.")
                .font(.app(11)).foregroundStyle(Paint.muted)
        }
    }

    private func course(_ item: StudyWeekItem) -> PlanTalk.Course? {
        state.plannedCourses(store).first { $0.key == item.course }
    }

    /// The days a level can go to. Empty for everything that stays where it is.
    private func choices(_ item: StudyWeekItem, on date: Date) -> [Date] {
        guard item.kind == .level, item.status != .cleared, let course = course(item) else { return [] }
        return store.movableDays(course).map(\.date).filter { $0 != date }
    }

    @discardableResult
    private func move(_ item: StudyWeekItem, from: Date, to: Date) -> Bool {
        guard !Swedish.calendar.isDate(from, inSameDayAs: to) else { return false }
        let done = item.kind == .level && item.status != .cleared
            ? course(item).flatMap { store.moveLevel(item.title, of: $0, from: from, to: to) } : nil
        refused = done == nil
        if let done { moved = done }
        return done != nil
    }

    /// One low row with what has no day yet, so that nothing is missing. The whole plan says more.
    @ViewBuilder private var withoutDay: some View {
        let courses = state.plannedCourses(store).map { (course: $0, levels: store.levelsWithoutDay($0)) }.filter { !$0.levels.isEmpty }
        if !courses.isEmpty {
            HStack(spacing: 10) {
                Label("Utan dag", systemImage: "calendar.badge.exclamationmark").font(.app(12, .semibold)).foregroundStyle(Paint.warning)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(courses, id: \.course.key) { item in
                            Button { showsPlan = true } label: {
                                HStack(spacing: 6) {
                                    EmblemView(badge: state.badge(key: item.course.key, name: item.course.name), size: 20)
                                    Text(verbatim: item.levels.joined(separator: ", ")).font(.app(12, .medium)).lineLimit(1)
                                        .frame(maxWidth: 320, alignment: .leading).fixedSize()
                                    Text(item.course.exam == nil ? "tentadatum saknas" : "hinns inte med")
                                        .font(.app(11)).foregroundStyle(Paint.muted)
                                }
                                .padding(.leading, 6).padding(.trailing, 12).frame(height: 32)
                                .background(Paint.inset, in: Capsule())
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .help(Text(verbatim: "\(item.course.name): \(item.levels.joined(separator: ", "))"))
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func column(_ date: Date, _ items: [StudyWeekItem]) -> some View {
        let isToday = Swedish.calendar.isDateInToday(date)
        let isPast = date < Swedish.calendar.startOfDay(for: .now)
        let minutes = store.minutesLeft(items)
        return VStack(spacing: 10) {
            DayHeader(day: date)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        StudyWeekRow(item: item, canStart: isToday && state.studySession == nil, store: store,
                                     days: choices(item, on: date)) { move(item, from: date, to: $0) }
                    }
                    if items.isEmpty {
                        Text(isPast ? "Inget" : "Ledigt").font(.app(12)).foregroundStyle(Paint.muted).padding(.top, 12)
                    }
                }
            }
            .scrollIndicators(.never)
            Text(verbatim: minutes > 0 ? FocusTimeLine.text(minutes * 60) : " ").font(.app(11)).foregroundStyle(Paint.muted)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(isToday || target == date ? Paint.accentInk : .clear, lineWidth: target == date ? 3 : 1.5))
    }
}

private struct StudyWeekRow: View {
    let item: StudyWeekItem
    let canStart: Bool
    let store: StudyStore
    /// Where it can be moved. Empty when it stays where it is.
    let days: [Date]
    let move: (Date) -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        if days.isEmpty {
            Button(action: open) { face }
                .buttonStyle(.plain)
                .disabled(item.course == nil)
                .help(Text(verbatim: "\(item.title), \(item.courseName)"))
                .accessibilityElement(children: .combine)
        } else {
            // Not a button, which would take the press that starts a drag.
            face
                .onTapGesture(perform: open)
                .draggable(item.id) { face.frame(width: 160) }
                .contextMenu {
                    Menu("Flytta till") {
                        ForEach(days.prefix(14), id: \.self) { day in
                            Button { move(day) } label: {
                                Text(verbatim: Swedish.string(day, .dateTime.weekday(.wide).day().month(.wide)))
                            }
                        }
                    }
                }
                .help("Dra till en annan dag, eller högerklicka för att flytta")
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { open() }
        }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                if let course = item.course { EmblemView(badge: state.badge(key: course, name: item.courseName), size: 20) }
                Text(verbatim: item.courseName).font(.app(10)).foregroundStyle(Paint.muted).lineLimit(1)
            }
            Text(verbatim: item.title).font(.app(12, .semibold)).lineLimit(3)
                .strikethrough(item.status == .cleared && item.kind == .handIn)
            if let note { Label(note.text, systemImage: note.icon).font(.app(10, .medium)).foregroundStyle(note.paint).lineLimit(1) }
        }
        .multilineTextAlignment(.leading)
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Paint.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(item.kind == .exam ? Paint.warning : .line))
        .opacity(item.status == .cleared ? 0.65 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 13))
    }

    private var starts: Bool { canStart && item.kind == .level && item.status == .planned }

    private var note: (text: LocalizedStringKey, icon: String, paint: Paint)? {
        switch (item.status, item.kind) {
        case (.cleared, .handIn): ("Inlämnad", "checkmark", .accentInk)
        case (.cleared, _): ("Klar", "checkmark", .accentInk)
        case (.missed, _): ("Missad", "exclamationmark", .warning)
        case (_, .exam): ("Tentadag", "flag", .warning)
        case (_, .handIn): ("Inlämning", "tray.and.arrow.up", .warning)
        case _ where starts: ("Starta", "play.fill", .accentInk)
        case _ where item.isRepeat: ("Repetition", "arrow.clockwise", .muted)
        default: nil
        }
    }

    /// Today's level starts at once. Everything else opens its course.
    private func open() {
        guard let course = item.course else { return }
        if starts {
            state.beginGuidedLevel(item.title, course: course, store: store)
        } else {
            state.selectedCourse = course
            if item.kind == .level { state.setStudyTool(.path, for: course) }
            if item.kind == .cards { state.setStudyTool(.cards, for: course) }
        }
    }
}

/// "Tenta 8 januari, om 7 d", or why there is none.
private struct ExamLine: View {
    let exam: Date?

    var body: some View {
        let calendar = Swedish.calendar
        Group {
            if let exam {
                let left = calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: calendar.startOfDay(for: exam)).day ?? 0
                if left < 0 { Text("Tentan har varit") }
                else if left == 0 { Text("Tenta i dag") }
                else { Text("Tenta \(Swedish.string(exam, .dateTime.day().month(.wide))), om \(left) d") }
            } else {
                Text("Inget tentadatum")
            }
        }
        .font(.app(11)).foregroundStyle(Paint.muted)
    }
}

/// Levels that are left but have no day yet, and why.
private struct WithoutDay: View {
    let levels: [String]
    let hasExam: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(hasExam ? "Hinns inte med före tentan" : "Har ingen dag, eftersom tentadatum saknas", systemImage: "calendar.badge.exclamationmark")
                .font(.app(11, .semibold)).foregroundStyle(Paint.warning)
            Text(verbatim: levels.joined(separator: ", ")).font(.app(12)).foregroundStyle(Paint.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// One course's plan as a list: the day, and what is done on it.
private struct CoursePlanCard: View {
    let course: PlanTalk.Course
    let store: StudyStore
    @Environment(AppState.self) private var state

    var body: some View {
        let days = store.planAhead(course)
        let standing = store.standing(course.key, name: course.name, exam: course.exam)
        VStack(alignment: .leading, spacing: 10) {
            Button { state.selectedCourse = course.key } label: {
                HStack(spacing: 10) {
                    EmblemView(badge: state.badge(key: course.key, name: course.name), size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: course.name).font(.app(15, .semibold)).lineLimit(1)
                        ExamLine(exam: course.exam)
                    }
                    Spacer(minLength: 0)
                    if standing.levels > 0 {
                        Text("\(standing.cleared) av \(standing.levels) nivåer").font(.app(11, .medium)).foregroundStyle(Paint.muted)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Öppna kursen")
            if course.exam == nil {
                Text("Välj ett tentadatum i kursen, så gör Snø en plan.").font(.app(12)).foregroundStyle(Paint.muted)
            } else if standing.levels == 0 {
                Text("Lägg till ämnen eller material i kursen, så gör Snø en plan.").font(.app(12)).foregroundStyle(Paint.muted)
            }
            ForEach(days, id: \.date) { row($0.date, $0.items) }
            let without = store.levelsWithoutDay(course)
            if !without.isEmpty { WithoutDay(levels: without, hasExam: course.exam != nil) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 20))
    }

    private func row(_ date: Date, _ items: [StudyWeekItem]) -> some View {
        let isToday = Swedish.calendar.isDateInToday(date)
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Group {
                if isToday { Text("I dag") } else {
                    Text(verbatim: Swedish.string(date, .dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                }
            }
            .font(.app(12, isToday ? .bold : .medium))
            .foregroundStyle(isToday ? Paint.accentInk : .muted)
            .frame(width: 84, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Image(systemName: icon(item)).font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(item.kind == .exam ? Paint.warning : .accentInk)
                            .frame(width: 14)
                        Text(verbatim: item.title).font(.app(13, item.kind == .level ? .regular : .semibold))
                            .strikethrough(item.status == .cleared)
                        if item.isRepeat { Text("Repetition").font(.app(10)).foregroundStyle(Paint.muted) }
                    }
                    .opacity(item.status == .cleared ? 0.6 : 1)
                    .accessibilityElement(children: .combine)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Paint.surface.opacity(isToday ? 0.9 : 0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private func icon(_ item: StudyWeekItem) -> String {
        switch item.kind {
        case .exam: "flag.fill"
        case .rehearsal: "star"
        case .handIn: "tray.and.arrow.up"
        case .cards: "rectangle.on.rectangle"
        case .level: item.status == .cleared ? "checkmark" : item.isRepeat ? "arrow.clockwise" : "circle"
        }
    }
}
