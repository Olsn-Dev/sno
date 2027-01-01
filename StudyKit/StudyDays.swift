import SwiftUI

/// What was planned for one day, kept so that a missed day can be noticed afterwards.
struct StudyDayLog: Codable, Equatable, Sendable, Identifiable {
    var id: Date { date }
    var date: Date
    var topics: [String]
    var done = false
    /// The day it was moved to. The move can be undone, which is why the missed day is kept.
    var movedTo: Date?
    /// Moved by the app itself. The day still counts against the streak, which a move by hand does not.
    var auto: Bool?
    /// The student took an automatic move back, so it is not done again.
    var kept: Bool?
    /// Let go after a longer break. The levels are still in the plan, which starts again from today.
    var dropped: Bool?
    /// Ticked off by the student. A sitting also ticks a day off, and then the levels decide what was missed.
    var byHand: Bool?
    /// Ended with "Klar för idag" with nothing cleared, which the streak counts as a day off.
    var ended: Bool?
}

extension StudyStore {
    /// Missed days older than this are let go.
    static let missedReach = 7
    /// This many missed days counts as a break.
    static let breakDays = 3

    /// Remembers the plan from today on. Earlier days stay as they were last planned, and done days are not rewritten.
    func logPlan(_ courseKey: String, exam: Date?, now: Date = .now) {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        let plan = plan(for: courseKey, exam: exam, now: now)
        guard !plan.isEmpty else { return }
        // Ticked days are kept however old they are, since they are counted before the exam.
        let held = heldTopics(courseKey, now: now) != nil
        let kept = study(courseKey).days.filter {
            $0.done || $0.date < today || $0.date == today && (held || $0.auto == true)
        }
        let coming = plan.filter { day in !day.topics.isEmpty && !kept.contains { $0.date == day.date } }
            .map { StudyDayLog(date: $0.date, topics: $0.topics) }
        let days = (kept + coming).sorted { $0.date < $1.date }
        if days != study(courseKey).days { update(courseKey) { $0.days = days } }
    }

    func missedDays(_ courseKey: String, now: Date = .now) -> [StudyDayLog] {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        guard let oldest = calendar.date(byAdding: .day, value: -Self.missedReach, to: today) else { return [] }
        let fixed = study(courseKey).plan.fixed
        return study(courseKey).days.filter { day in
            guard day.date >= oldest, day.date < today, day.byHand != true, day.dropped != true else { return false }
            guard !day.topics.allSatisfy({ isPassed(courseKey, $0) }) else { return false }
            guard day.movedTo != nil else { return true }
            // Moved as long as every level is cleared since, or still has a place of its own after that day.
            return !day.topics.allSatisfy { topic in
                isPassed(courseKey, topic) || fixed.contains { $0.key > day.date && $0.value.contains(topic) }
            }
        }
    }

    func isDone(_ courseKey: String, _ date: Date) -> Bool {
        doneTopics(courseKey, date) != nil
    }

    /// What was ticked off that day. The plan may have picked other topics since.
    func doneTopics(_ courseKey: String, _ date: Date) -> [String]? {
        study(courseKey).days.first { Swedish.calendar.isDate($0.date, inSameDayAs: date) && $0.done }?.topics
    }

    func setDone(_ courseKey: String, _ date: Date, _ done: Bool, topics: [String] = [], byHand: Bool = false) {
        let day = Swedish.calendar.startOfDay(for: date)
        update(courseKey) {
            if let index = $0.days.firstIndex(where: { $0.date == day }) {
                $0.days[index].done = done
                if !done { $0.days[index].byHand = nil } else if byHand { $0.days[index].byHand = true }
                if done, !topics.isEmpty { $0.days[index].topics = topics }
            } else if done {
                $0.days.append(StudyDayLog(date: day, topics: topics, done: true, byHand: byHand ? true : nil))
                $0.days.sort { $0.date < $1.date }
            }
        }
    }

    /// The next pass that can take what was missed. Nil when only rest and rehearsal days are left.
    func moveTarget(_ courseKey: String, exam: Date?, now: Date = .now) -> PlanDay? {
        plan(for: courseKey, exam: exam, now: now).first { !$0.isRest && !$0.isRehearsal && !isDone(courseKey, $0.date) }
    }

    /// A level that was planned for one day and now has another.
    struct Placement: Codable, Equatable, Sendable {
        let topic: String
        let course: String
        let date: Date
    }

    /// Puts each missed level of one course on the coming day that suits it best: the one with the least to do
    /// over all courses, and among those one with something that the level is connected to. It is a change of the
    /// plan like any other, so it can be undone. `automatic` leaves alone what the student has put back.
    @discardableResult
    func placeMissed(_ courseKey: String, among courses: [PlanTalk.Course], automatic: Bool,
                     now: Date = .now) -> [Placement] {
        let missed = missedDays(courseKey, now: now).filter { !automatic || $0.kept != true }
        guard !missed.isEmpty, let course = courses.first(where: { $0.key == courseKey }) else { return [] }
        let today = Swedish.calendar.startOfDay(for: now)
        // A test taken today holds today's levels, so nothing is added to them.
        guard var picker = dayPicker(courseKey, among: courses, from: today, now: now,
                                     skipToday: heldTopics(courseKey, now: now) != nil) else { return [] }
        var changed: [Date: [String]] = [:]
        var placed: [Placement] = []
        var targets: [Date: Date] = [:]
        /// A level missed several days running is still one level.
        var given: [String: Date] = [:]
        /// Days with a level that every day was too full for. The plan's own queue brings it back.
        var unplaced: Set<Date> = []
        for log in missed {
            for topic in log.topics where !isPassed(courseKey, topic) {
                if let date = given[topic] {
                    targets[log.date] = targets[log.date] ?? date
                    continue
                }
                guard let (date, added) = picker.place(topic) else {
                    unplaced.insert(log.date)
                    continue
                }
                changed[date] = picker.days[date]
                given[topic] = date
                targets[log.date] = targets[log.date] ?? date
                // Only what was given a new place is told.
                if added { placed.append(Placement(topic: topic, course: course.name, date: date)) }
            }
        }
        if !unplaced.isEmpty {
            update(courseKey) {
                for index in $0.days.indices where unplaced.contains($0.days[index].date) { $0.days[index].dropped = true }
            }
        }
        guard !changed.isEmpty else { return [] }
        var adjustments = study(courseKey).plan
        if adjustments.start == nil { adjustments.start = today }
        adjustments.fixed.merge(changed) { _, new in new }
        changePlan(courseKey, to: adjustments)
        update(courseKey) {
            for index in $0.days.indices {
                guard let target = targets[$0.days[index].date] else { continue }
                $0.days[index].movedTo = target
                $0.days[index].auto = automatic ? true : nil
            }
        }
        logPlan(courseKey, exam: course.exam, now: now)
        return placed
    }

    /// The coming days a level of one course can go to, with what is already on them.
    private func dayPicker(_ courseKey: String, among courses: [PlanTalk.Course], from first: Date, now: Date,
                           skipToday: Bool) -> DayPicker? {
        guard let course = courses.first(where: { $0.key == courseKey }) else { return nil }
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        let coming = plan(for: courseKey, exam: course.exam, now: now).filter { day in
            !day.isRest && !day.isRehearsal && !isDone(courseKey, day.date) && day.date >= first
                && !(skipToday && day.date == today)
        }
        guard !coming.isEmpty else { return nil }
        var load: [Date: Int] = [:]
        for other in courses {
            for day in plan(for: other.key, exam: other.exam, now: now) { load[day.date, default: 0] += day.topics.count }
        }
        // Within a week when there are study days then. A lighter day far off would let the level drift.
        let soon = calendar.date(byAdding: .day, value: 7, to: today)!
        let near = coming.map(\.date).filter { $0 <= soon }
        return DayPicker(pool: near.isEmpty ? coming.map(\.date) : near,
                         days: Dictionary(coming.map { ($0.date, $0.topics) }) { first, _ in first },
                         load: load, links: study(courseKey).links, cap: dayCap)
    }

    /// The levels of one course that are planned for today and not cleared. A sitting can tick off the day
    /// without clearing them, so that does not count here.
    private func leftToday(_ courseKey: String, exam: Date?, now: Date) -> [String] {
        guard let day = today(courseKey, exam: exam, now: now) else { return [] }
        return day.topics.filter { !isPassed(courseKey, $0) }
    }

    /// Whether there is anything today that can be moved to a later day.
    func canEndDay(_ courses: [PlanTalk.Course], now: Date = .now) -> Bool {
        let tomorrow = Swedish.calendar.date(byAdding: .day, value: 1, to: Swedish.calendar.startOfDay(for: now))!
        return courses.contains { course in
            !leftToday(course.key, exam: course.exam, now: now).isEmpty
                && dayPicker(course.key, among: courses, from: tomorrow, now: now, skipToday: true) != nil
        }
    }

    /// What happens to a day at midnight, done now: what was cleared stays on today, and the rest gets new days.
    func endDay(_ courses: [PlanTalk.Course], now: Date = .now) {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        for course in courses {
            let left = leftToday(course.key, exam: course.exam, now: now)
            guard !left.isEmpty,
                  var picker = dayPicker(course.key, among: courses, from: tomorrow, now: now, skipToday: true)
            else { continue }
            let study = study(course.key)
            let planned = self.today(course.key, exam: course.exam, now: now)?.topics ?? []
            let cleared = topicNames(for: course.key).filter { topic in
                study.passed[topic.lowercased()].map { planned.contains(topic) || calendar.isDate($0, inSameDayAs: now) } == true
            }
            var changed: [Date: [String]] = [:]
            var placed: [Placement] = []
            for topic in left {
                guard let (date, _) = picker.place(topic) else { continue }
                changed[date] = picker.days[date]
                placed.append(Placement(topic: topic, course: course.name, date: date))
            }
            let log = study.days.first { $0.date == today }
            var adjustments = study.plan
            if adjustments.start == nil { adjustments.start = today }
            adjustments.fixed.merge(changed) { _, new in new }
            adjustments.fixed[today] = cleared
            // A day that was already ticked off stays ticked off.
            let wasDone = isDone(course.key, now)
            changePlan(course.key, to: adjustments)
            update(course.key) {
                $0.days.removeAll { $0.date == today }
                // With nothing cleared it is a day off: the streak neither grows nor breaks.
                $0.days.append(cleared.isEmpty && !wasDone
                    ? StudyDayLog(date: today, topics: planned, movedTo: placed.first?.date, auto: true, dropped: true, ended: true)
                    : StudyDayLog(date: today, topics: cleared.isEmpty ? planned : cleared, done: true))
                $0.days.sort { $0.date < $1.date }
            }
            logPlan(course.key, exam: course.exam, now: now)
            placements += placed
            placementsBefore.append(.init(course: course, plan: study.plan, missed: [],
                                          after: self.study(course.key).plan, day: today, log: log))
        }
    }

    /// Whether any of it is still as it was left, and so can be taken back.
    var canUndoPlacements: Bool { placementsBefore.contains { study($0.course.key).plan == $0.after } }

    /// Run when the dashboard is shown. What it did is kept so that it can be told and taken back.
    func placeAllMissed(_ courses: [PlanTalk.Course], now: Date = .now) {
        // After a few days away nothing is piled on. The plan is already shared out from today.
        let away = Set(courses.flatMap { missedDays($0.key, now: now).filter { $0.kept != true && !$0.done }.map(\.date) })
        if away.count >= Self.breakDays {
            for course in courses {
                let dates = Set(missedDays(course.key, now: now).map(\.date))
                update(course.key) {
                    for index in $0.days.indices where dates.contains($0.days[index].date) { $0.days[index].dropped = true }
                }
            }
            welcomeBack = true
            return
        }
        for course in courses where course.exam != nil {
            let plan = study(course.key).plan
            let dates = Set(missedDays(course.key, now: now).map(\.date))
            let placed = placeMissed(course.key, among: courses, automatic: true, now: now)
            guard !placed.isEmpty else { continue }
            placements += placed
            placementsBefore.append(.init(course: course, plan: plan, missed: dates, after: study(course.key).plan))
        }
    }

    struct PlacementUndo: Codable, Equatable, Sendable {
        let course: PlanTalk.Course
        let plan: PlanAdjustments
        let missed: Set<Date>
        var after: PlanAdjustments?
        /// Set when the day was ended by hand, with what was noted for it before.
        var day: Date?
        var log: StudyDayLog?
    }

    func undoPlacements() {
        // Newest first, so that the oldest plan of a course is the one that stays.
        for old in placementsBefore.reversed() where study(old.course.key).plan == old.after {
            changePlan(old.course.key, to: old.plan)
            update(old.course.key) {
                for index in $0.days.indices where old.missed.contains($0.days[index].date) {
                    $0.days[index].movedTo = nil
                    $0.days[index].auto = nil
                    $0.days[index].kept = true
                }
                if let day = old.day {
                    $0.days.removeAll { $0.date == day }
                    if let log = old.log { $0.days.append(log) }
                    $0.days.sort { $0.date < $1.date }
                }
            }
            logPlan(old.course.key, exam: old.course.exam)
        }
        forgetPlacements()
    }

    func forgetPlacements() {
        placements = []
        placementsBefore = []
    }
}

/// Finds the day a level suits best: the least to do over all courses, then something it is connected to.
private struct DayPicker {
    let pool: [Date]
    var days: [Date: [String]]
    var load: [Date: Int]
    let links: [ConceptLink]
    let cap: Int

    private func connected(_ topic: String, _ others: [String]) -> Bool {
        let topic = topic.lowercased(), others = others.map { $0.lowercased() }
        return links.contains { link in
            let from = link.from.lowercased(), to = link.to.lowercased()
            return from == topic && others.contains(to) || to == topic && others.contains(from)
        }
    }

    /// The day, and whether the level was added to it or was there already.
    mutating func place(_ topic: String) -> (Date, added: Bool)? {
        // What comes back within the week anyway stays there, and only gets to keep that place.
        if let already = pool.first(where: { days[$0]?.contains(topic) == true }) { return (already, false) }
        // A day that is full is left alone. The level stays in the queue of the plan.
        let best = pool.filter { (load[$0] ?? 0) < cap }.min { a, b in
            let first = (load[a] ?? 0, connected(topic, days[a] ?? []) ? 0 : 1, days[a]?.isEmpty == false ? 0 : 1)
            let second = (load[b] ?? 0, connected(topic, days[b] ?? []) ? 0 : 1, days[b]?.isEmpty == false ? 0 : 1)
            return first == second ? a < b : first < second
        }
        if let best {
            days[best, default: []].append(topic)
            load[best, default: 0] += 1
        }
        return best.map { ($0, true) }
    }
}

/// The passes of the last week that were not ticked off.
struct MissedDays: View {
    @Environment(AppState.self) private var state
    let courseKey: String
    let store: StudyStore
    let exam: Date?

    var body: some View {
        let missed = store.missedDays(courseKey)
        if !missed.isEmpty {
            Inset {
                Text("Missade pass").font(.app(14, .semibold))
                ForEach(missed) { day in
                    HStack(spacing: 12) {
                        Text(verbatim: Swedish.string(day.date, .dateTime.weekday(.abbreviated).day().month()))
                            .font(.app(12, .semibold)).frame(width: 100, alignment: .leading)
                        Text(verbatim: day.topics.joined(separator: " · ")).font(.app(12))
                        Spacer(minLength: 8)
                        PillButton(title: "Jag gjorde det", icon: "checkmark") { store.setDone(courseKey, day.date, true, byHand: true) }
                    }
                }
                if store.moveTarget(courseKey, exam: exam) != nil {
                    PillButton(title: "Lägg ut på bästa dagarna", icon: "arrow.turn.down.right", style: .dark) {
                        store.placeMissed(courseKey, among: state.plannedCourses(store), automatic: false)
                    }
                }
            }
        }
    }
}

/// Ticks a day off, or takes the tick back.
struct DoneToggle: View {
    let done: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 15))
                .foregroundStyle(done ? Paint.accent : Paint.muted)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(done ? "Avbockat" : "Bocka av")
        .accessibilityLabel(done ? Text("Avbockat") : Text("Bocka av"))
    }
}
