import Foundation

/// A short warm up on what went worst last time, before going on.
struct Recap: Equatable, Codable, Sendable {
    /// One question and the reply to it, so that it does not make a level long.
    static let replies = 2

    var topics: [String]
    /// Questions the student got wrong, from the cards made of them.
    var missed: [String]
    /// Set when it is the questions just missed on the final test that are practised.
    var fromTest: Bool?

    /// What went wrong on a graded test, to practise until it sits. Nil when nothing did.
    static func missed(on test: LevelTest) -> Recap? {
        guard let results = test.results else { return nil }
        let missed = zip(test.questions.indices, results).compactMap { index, result -> String? in
            guard result.rating <= 3, test.answers.indices.contains(index) else { return nil }
            let answer = test.answers[index].isEmpty ? "(inget svar)" : test.answers[index]
            return "Fråga: \(test.questions[index].prefix(300))\nStudentens svar: \(answer.prefix(300))\n"
                + "Rättningen: \(result.feedback.prefix(500))"
        }
        return missed.isEmpty ? nil : Recap(topics: [test.topic], missed: missed, fromTest: true)
    }

    /// Room for a couple of replies to each missed question.
    var length: Int { fromTest == true ? missed.count * 3 : Self.replies }

    var rules: String {
        if fromTest == true {
            return "\n\n# Öva på det missade\nStudenten klarade inte slutprovet om " + topics.joined(separator: ", ")
                + ". Träna på det som missades, ett i taget, före allt annat och även om planen är klar. Börja direkt "
                + "med det första: förklara kort vad som saknades och ställ sedan en ny fråga om samma sak, inte "
                + "provfrågan igen. Gå vidare när studenten har förstått. Sätt ready till true först när allt är "
                + "genomgånget, och hänvisa då till slutprovet.\n" + missed.map { "- \($0)" }.joined(separator: "\n")
        }
        var text = "\n\n# Repetition först\nBörja med en kort repetition innan du går vidare: en enda fråga. "
            + "Studenten hade svårast för det här senast: " + topics.joined(separator: ", ")
            + ". Säg det, och att det är en repetition, och gå vidare när frågan är klar. Vill studenten hoppa över den, gör det direkt."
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
