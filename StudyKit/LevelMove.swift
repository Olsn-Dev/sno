import Foundation

/// One level moved by hand in the study calendar, kept so that it can be taken back.
struct LevelMove: Equatable, Sendable {
    let topic: String
    let course: PlanTalk.Course
    let from: Date
    let to: Date
    let after: PlanAdjustments
    /// The missed day is marked as moved by this move.
    let closedDay: Bool
}

extension StudyStore {
    /// The days a level can be moved to or from: today and on, before the exam, and not one that is already done.
    func movableDays(_ course: PlanTalk.Course, now: Date = .now) -> [PlanDay] {
        plan(for: course.key, exam: course.exam, now: now).filter { !$0.isRehearsal && !isDone(course.key, $0.date) }
    }

    /// Moves one level and leaves everything else where it is. Nil when it cannot be moved there.
    func moveLevel(_ topic: String, of course: PlanTalk.Course, from: Date, to: Date, now: Date = .now) -> LevelMove? {
        let key = course.key
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        let from = calendar.startOfDay(for: from), to = calendar.startOfDay(for: to)
        let days = movableDays(course, now: now)
        // After a level test today holds other levels than the plan says.
        func topics(_ date: Date) -> [String]? {
            guard let day = days.first(where: { $0.date == date }) else { return nil }
            return date == today ? self.today(key, exam: course.exam, now: now)?.topics ?? day.topics : day.topics
        }
        guard from != to, let target = topics(to) else { return nil }
        var changed = [to: target.contains(topic) ? target : target + [topic]]
        if from < today {
            guard !isPassed(key, topic), study(key).days.contains(where: { $0.date == from && $0.topics.contains(topic) })
            else { return nil }
        } else {
            guard let source = topics(from), source.contains(topic) else { return nil }
            changed[from] = source.filter { $0 != topic }
        }
        var adjustments = study(key).plan
        if adjustments.start == nil { adjustments.start = today }
        adjustments.fixed.merge(changed) { _, new in new }
        for (date, topics) in changed {
            adjustments.repeats = (adjustments.repeats ?? [:]).merging([date: topics.filter { isPassed(key, $0) }]) { _, new in new }
        }
        changePlan(key, to: adjustments)
        // A missed day is moved once every level of it is cleared or has a new day.
        var closed = false
        if from < today {
            update(key) { study in
                guard let index = study.days.firstIndex(where: { $0.date == from }), study.days[index].movedTo == nil,
                      study.days[index].topics.allSatisfy({ topic in
                          study.passed[topic.lowercased()] != nil
                              || study.plan.fixed.contains { $0.key > from && $0.value.contains(topic) }
                      }) else { return }
                study.days[index].movedTo = to
                closed = true
            }
        }
        logPlan(key, exam: course.exam, now: now)
        return LevelMove(topic: topic, course: course, from: from, to: to, after: adjustments, closedDay: closed)
    }

    /// Only while the plan is as the move left it, so that nothing later is lost.
    func canUndo(_ move: LevelMove) -> Bool { study(move.course.key).plan == move.after }

    func undo(_ move: LevelMove, now: Date = .now) {
        guard canUndo(move) else { return }
        undoPlan(move.course.key)
        if move.closedDay {
            update(move.course.key) { study in
                for index in study.days.indices where study.days[index].date == move.from { study.days[index].movedTo = nil }
            }
        }
        logPlan(move.course.key, exam: move.course.exam, now: now)
    }
}
