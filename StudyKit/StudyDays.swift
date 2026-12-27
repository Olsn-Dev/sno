import SwiftUI

/// What was planned for one day, kept so that a missed day can be noticed afterwards.
struct StudyDayLog: Codable, Equatable, Sendable, Identifiable {
    var id: Date { date }
    var date: Date
    var topics: [String]
    var done = false
    /// The day it was moved to. The move can be undone, which is why the missed day is kept.
    var movedTo: Date?
}

extension StudyStore {
    /// Missed days older than this are let go.
    static let missedReach = 7

    /// Remembers the plan from today on. Earlier days stay as they were last planned, and done days are not rewritten.
    func logPlan(_ courseKey: String, exam: Date?, now: Date = .now) {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        let plan = plan(for: courseKey, exam: exam, now: now)
        guard !plan.isEmpty, let oldest = calendar.date(byAdding: .day, value: -Self.missedReach, to: today) else { return }
        // Ticked days are kept however old they are, since they are counted before the exam.
        let held = heldTopics(courseKey, now: now) != nil
        let kept = study(courseKey).days.filter {
            $0.done || $0.date >= oldest && $0.date < today || held && $0.date == today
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
            guard day.date >= oldest, day.date < today, !day.done else { return false }
            guard let target = day.movedTo, let there = fixed[target] else { return true }
            return !day.topics.allSatisfy(there.contains)
        }
    }

    func isDone(_ courseKey: String, _ date: Date) -> Bool {
        doneTopics(courseKey, date) != nil
    }

    /// What was ticked off that day. The plan may have picked other topics since.
    func doneTopics(_ courseKey: String, _ date: Date) -> [String]? {
        study(courseKey).days.first { Swedish.calendar.isDate($0.date, inSameDayAs: date) && $0.done }?.topics
    }

    func setDone(_ courseKey: String, _ date: Date, _ done: Bool, topics: [String] = []) {
        let day = Swedish.calendar.startOfDay(for: date)
        update(courseKey) {
            if let index = $0.days.firstIndex(where: { $0.date == day }) {
                $0.days[index].done = done
                if done, !topics.isEmpty { $0.days[index].topics = topics }
            } else if done {
                $0.days.append(StudyDayLog(date: day, topics: topics, done: true))
                $0.days.sort { $0.date < $1.date }
            }
        }
    }

    /// The next pass that can take what was missed. Nil when only rest and rehearsal days are left.
    func moveTarget(_ courseKey: String, exam: Date?, now: Date = .now) -> PlanDay? {
        plan(for: courseKey, exam: exam, now: now).first { !$0.isRest && !$0.isRehearsal && !isDone(courseKey, $0.date) }
    }

    /// Adds what was missed to the next pass that can take it. Returns false when there is none before the exam.
    /// It is a change of the plan like any other, so it can be undone.
    @discardableResult
    func moveMissed(_ courseKey: String, exam: Date?, now: Date = .now) -> Bool {
        let missed = missedDays(courseKey, now: now)
        guard !missed.isEmpty, let target = moveTarget(courseKey, exam: exam, now: now) else { return false }
        var topics = target.topics
        for topic in missed.flatMap(\.topics) where !topics.contains(topic) { topics.append(topic) }
        var adjustments = study(courseKey).plan
        if adjustments.start == nil { adjustments.start = Swedish.calendar.startOfDay(for: now) }
        adjustments.fixed[target.date] = topics
        changePlan(courseKey, to: adjustments)
        let moved = Set(missed.map(\.date))
        update(courseKey) {
            for index in $0.days.indices where moved.contains($0.days[index].date) { $0.days[index].movedTo = target.date }
        }
        logPlan(courseKey, exam: exam, now: now)
        return true
    }
}

/// The passes of the last week that were not ticked off.
struct MissedDays: View {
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
                        PillButton(title: "Jag gjorde det", icon: "checkmark") { store.setDone(courseKey, day.date, true) }
                    }
                }
                if store.moveTarget(courseKey, exam: exam) != nil {
                    PillButton(title: "Flytta till nästa pass", icon: "arrow.turn.down.right", style: .dark) {
                        store.moveMissed(courseKey, exam: exam)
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
