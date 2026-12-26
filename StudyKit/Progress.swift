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
    var documentID: UUID
    var page: Int
    var quote: String
    var due: Date
    var interval = 0
    var ease = 2.5

    enum Grade: CaseIterable, Sendable { case again, hard, good }

    /// Spaced repetition in plain code, a simplified SM-2.
    func reviewed(_ grade: Grade, on now: Date, calendar: Calendar = .current) -> Flashcard {
        var card = self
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
}

enum StudyPlan {
    static let minutesPerSession = 45
    static let longest = 60

    /// Gives more time to what is worth more and what the student knows less. The last day is a rehearsal.
    static func make(topics: [PlanTopic], from now: Date, exam: Date, minutesPerDay: Int,
                     calendar: Calendar = .current) -> [PlanDay] {
        let start = calendar.startOfDay(for: now)
        let available = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: exam)).day ?? 0
        guard available > 0, !topics.isEmpty else { return [] }
        let count = min(available, longest)
        let sessions = max(1, minutesPerDay / minutesPerSession)
        // An unknown topic is treated as half known.
        let need = topics.map { max(0.1, $0.weight) * (1.2 - ($0.mastery ?? 0.5)) }
        var given = Array(repeating: 0, count: topics.count)
        return (0..<count).map { offset in
            let date = calendar.date(byAdding: .day, value: available - count + offset, to: start) ?? start
            if offset == count - 1, count > 1 { return PlanDay(date: date, topics: [], isRehearsal: true) }
            var today: [String] = []
            for _ in 0..<min(sessions, topics.count) {
                let next = topics.indices.filter { !today.contains(topics[$0].name) }
                    .max { need[$0] / Double(given[$0] + 1) < need[$1] / Double(given[$1] + 1) }
                guard let next else { break }
                given[next] += 1
                today.append(topics[next].name)
            }
            return PlanDay(date: date, topics: today, isRehearsal: false)
        }
    }
}
