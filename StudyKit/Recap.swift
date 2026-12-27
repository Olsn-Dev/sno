import Foundation

/// A short warm up on what went worst last time, before going on.
struct Recap: Equatable, Codable, Sendable {
    /// It takes a few replies, one question at a time.
    static let replies = 4

    var topics: [String]
    /// Questions the student got wrong, from the cards made of them.
    var missed: [String]

    var rules: String {
        var text = "\n\n# Repetition först\nBörja med en kort repetition innan du går vidare: 2–3 frågor, en i taget. "
            + "Studenten hade svårast för det här senast: " + topics.joined(separator: ", ")
            + ". Säg det, och att det är en repetition, och gå vidare när frågorna är klara. Vill studenten hoppa över den, gör det direkt."
        if !missed.isEmpty {
            text += "\nStudenten svarade fel på det här tidigare:\n" + missed.map { "- \($0.prefix(300))" }.joined(separator: "\n")
        }
        return text
    }
}

extension CourseStudy {
    /// The weakest topics of the last day with any answers. With `beforeToday` only earlier days count,
    /// so that a day off loses nothing and today's own answers do not come back at once.
    func recap(now: Date = .now, beforeToday: Bool, calendar: Calendar = .current) -> Recap? {
        let today = calendar.startOfDay(for: now)
        let past = beforeToday ? events.filter { $0.date < today } : events
        guard let last = past.map(\.date).max() else { return nil }
        let day = past.filter { calendar.isDate($0.date, inSameDayAs: last) }
        var scores: [(topic: String, score: Double)] = []
        for (topic, answers) in Dictionary(grouping: day, by: { $0.topic }) {
            let total: Double = answers.reduce(0) { $0 + $1.score }
            let score = total / Double(answers.count)
            if score < 0.8 { scores.append((topic, score)) }
        }
        scores.sort { $0.score != $1.score ? $0.score < $1.score : $0.topic < $1.topic }
        let weak: [String] = scores.prefix(2).map { $0.topic }
        guard !weak.isEmpty else { return nil }
        let names = Set(weak.map { $0.lowercased() })
        let missed = cards.filter { $0.page == nil && names.contains($0.topic.lowercased()) }.suffix(3).map(\.front)
        return Recap(topics: weak, missed: Array(missed))
    }
}
