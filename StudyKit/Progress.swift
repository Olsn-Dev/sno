import Foundation

/// Something the student answered. Events are only ever added; mastery is computed from them.
struct StudyEvent: Codable, Equatable, Sendable {
    var topic: String
    /// 0 is wrong, 1 is right.
    var score: Double
    var date: Date
}

enum Mastery {
    static let minimumEvents = 2

    /// Nil when there is too little to say anything. Recent answers count more.
    static func of(_ topic: String, in events: [StudyEvent]) -> Double? {
        let scores = events.filter { $0.topic.lowercased() == topic.lowercased() }.sorted { $0.date > $1.date }.map(\.score)
        guard scores.count >= minimumEvents else { return nil }
        var sum = 0.0, weights = 0.0, weight = 1.0
        for score in scores {
            sum += score * weight
            weights += weight
            weight *= 0.7
        }
        return sum / weights
    }
}

struct Flashcard: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var front: String
    var back: String
    var topic: String
    /// Nil for a card made from a mistake, which has no page to show.
    var documentID: UUID?
    var page = 0
    var quote = ""
    var due: Date
    var interval = 0
    var ease = 2.5
    /// The student was sure of an answer that was wrong, so this comes first.
    var sure: Bool?

    var fromMistake: Bool { documentID == nil }

    enum Grade: CaseIterable, Sendable { case again, hard, good }

    /// Spaced repetition in plain code, a simplified SM-2.
    /// A card is never put off past the exam: it comes back the day before at the latest.
    func reviewed(_ grade: Grade, on now: Date, exam: Date? = nil, calendar: Calendar = .current) -> Flashcard {
        var card = self
        card.sure = nil
        switch grade {
        case .again:
            card.interval = 0
            card.ease = max(1.3, ease - 0.2)
        case .hard:
            card.interval = max(1, Int((Double(interval) * 1.2).rounded()))
            card.ease = max(1.3, ease - 0.15)
        case .good:
            card.interval = interval == 0 ? 1 : interval == 1 ? 3 : Int((Double(interval) * ease).rounded())
        }
        // A card not known comes back today, but after the others that are waiting.
        card.due = card.interval == 0 ? now
            : calendar.date(byAdding: .day, value: card.interval, to: calendar.startOfDay(for: now)) ?? now
        if let exam, card.interval > 0 {
            let today = calendar.startOfDay(for: now)
            let examDay = calendar.startOfDay(for: exam)
            if examDay > today, card.due >= examDay,
               let dayBefore = calendar.date(byAdding: .day, value: -1, to: examDay),
               let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) {
                card.due = max(tomorrow, dayBefore)
            }
        }
        return card
    }
}

struct PlanTopic: Equatable, Sendable {
    let name: String
    /// How much it has been worth on old exams.
    let weight: Double
    let mastery: Double?
}

struct PlanDay: Equatable, Identifiable, Sendable {
    var id: Date { date }
    let date: Date
    let topics: [String]
    let isRehearsal: Bool
    var isRest = false
}

enum StudyPlan {
    static let minutesPerSession = 45
    static let longest = 60

    /// Gives more time to what is worth more and what the student knows less. The last day of study is a rehearsal.
    static func make(topics: [PlanTopic], from now: Date, exam: Date, minutesPerDay: Int,
                     adjustments: PlanAdjustments = PlanAdjustments(), calendar: Calendar = .current,
                     order: [String] = [], minutesPerLevel: Int = minutesPerSession, open: Int? = nil,
                     uncleared: Set<String> = [], seen: [String: Int] = [:], finished: Set<String> = [], limit: ((Date) -> Int?)? = nil) -> [PlanDay] {
        let today = calendar.startOfDay(for: now)
        // Always shared out from today. Counting from an earlier day put levels on days that had already been.
        let available = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: exam)).day ?? 0
        guard available > 0, !topics.isEmpty else { return [] }
        let count = min(available, longest)
        let dates = (0..<count).map { calendar.date(byAdding: .day, value: available - count + $0, to: today) ?? today }
        func rests(_ date: Date) -> Bool {
            adjustments.restDates.contains(date) || adjustments.restWeekdays.contains(calendar.component(.weekday, from: date))
                && adjustments.studyDates?.contains(date) != true
        }
        let studyDates = dates.filter { !rests($0) }
        let rehearsal = studyDates.count > 1 ? studyDates.last : nil
        // Slower levels mean fewer a day, but never so few that a topic cannot come up before the exam.
        let usual = max(1, minutesPerDay / minutesPerSession)
        let studyDays = max(1, studyDates.count - (rehearsal == nil ? 0 : 1))
        let needed = ((open ?? topics.count) + studyDays - 1) / studyDays
        let sessions = max(1, min(usual, max(minutesPerDay / max(minutesPerSession, minutesPerLevel), needed)))
        // When not everything fits, what counts most goes first, not the order the approach asks for.
        let order = uncleared.count > studyDays * sessions ? [] : order
        // An unknown topic is treated as half known.
        let need = topics.map { max(0.1, $0.weight) * (adjustments.focus[$0.name] ?? 1) * (1.2 - ($0.mastery ?? 0.5)) }
        // How often a topic has already come up, so that repeats go on taking turns from one day to the next.
        var given = topics.map { seen[$0.name] ?? 0 }
        let days = dates.map { date in
            if rests(date) { return PlanDay(date: date, topics: [], isRehearsal: false, isRest: true) }
            if date == rehearsal { return PlanDay(date: date, topics: [], isRehearsal: true) }
            var chosen: [String] = []
            for _ in 0..<min(sessions, limit.flatMap { $0(date) } ?? sessions, topics.count) {
                // With an order of its own, every topic comes once in that order before need decides.
                let first = order.lazy.compactMap { name in topics.firstIndex { $0.name == name } }
                    .first { given[$0] == 0 && !chosen.contains(topics[$0].name) }
                // Everything not yet cleared comes up once before anything is repeated.
                let unseen = topics.indices.filter {
                    given[$0] == 0 && uncleared.contains(topics[$0].name) && !chosen.contains(topics[$0].name)
                }.max { need[$0] < need[$1] }
                let next = first ?? unseen ?? topics.indices.filter { !chosen.contains(topics[$0].name) }
                    .max { need[$0] / Double(given[$0] + 1) < need[$1] / Double(given[$1] + 1) }
                guard let next else { break }
                given[next] += 1
                chosen.append(topics[next].name)
            }
            return PlanDay(date: date, topics: chosen, isRehearsal: false)
        }
        // Days set by hand come last, so that moving one does not reshuffle the others.
        var planned = days.map { day in
            guard let set = adjustments.fixed[day.date], !day.isRehearsal, !(day.isRest && set.isEmpty) else { return day }
            // A level cleared since the day was set does not come back while others are still waiting.
            // What was cleared today stays, since today is where it is kept.
            let waiting = uncleared.isEmpty ? set : set.filter {
                !finished.contains($0) || adjustments.repeats?[day.date]?.contains($0) == true
            }
            guard !waiting.isEmpty || set.isEmpty else { return day }
            return PlanDay(date: day.date, topics: waiting, isRehearsal: false)
        }
        // A day set by hand takes the place of what was shared out to it. A level that was only there gets the
        // place of something that comes back anyway, on the earliest such day, so that no day grows.
        let open = planned.indices.filter {
            !planned[$0].isRest && !planned[$0].isRehearsal && adjustments.fixed[planned[$0].date] == nil
        }
        var times = Dictionary(planned.flatMap(\.topics).map { ($0, 1) }, uniquingKeysWith: +)
        for name in topics.map(\.name) where uncleared.contains(name) && times[name] == nil {
            guard let (day, place) = open.lazy.compactMap({ day in
                planned[day].topics.lastIndex { !uncleared.contains($0) || times[$0, default: 0] > 1 }.map { (day, $0) }
            }).first else { break }
            var changed = planned[day].topics
            times[changed[place], default: 0] -= 1
            changed[place] = name
            times[name] = 1
            planned[day] = PlanDay(date: planned[day].date, topics: changed, isRehearsal: false)
        }
        return planned
    }
}
