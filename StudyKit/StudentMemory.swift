import Foundation

// What Snø knows about the student across all courses: what is kept, for how long, and who may change it.
// Nothing here calls an AI. What is sent and read back is in `MemoryNotes`.

/// One thing about the student.
struct StudentFact: Codable, Equatable, Identifiable, Sendable {
    enum Topic: String, Codable, CaseIterable, Identifiable, Sendable {
        case learning, trouble, strength, goal, studies, habits, wishes
        var id: Self { self }
    }

    /// A time and a place where Snø noticed something, before it is sure.
    struct Sighting: Codable, Equatable, Sendable {
        var date: Date
        var chat: String
    }

    var id = UUID()
    var topic: Topic
    var text: String
    /// The key of the only course it holds for. Nil when it holds everywhere.
    var course: String?
    /// Written or confirmed by the student in the profile. Snø changes it only when the student says so.
    var byStudent = false
    var added = Date.now
    var confirmed = Date.now
    /// The last day it holds.
    var until: Date?
    var sightings: [Sighting]?
}

/// What an answer did to the list, shown under it and possible to take back.
struct MemoryChange: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable { case added, changed, forgotten }

    var id = UUID()
    var kind: Kind
    var fact: StudentFact
    /// What stood there before a change.
    var before: StudentFact?
    var undone: Bool?
}

struct StudentMemory: Codable, Equatable, Sendable {
    /// Short enough to go along with every question.
    static let limit = 20
    static let textLimit = 120
    static let unsureLimit = 10
    /// How often something must be noticed, in at least two sittings, before it counts.
    static let sightingsNeeded = 3

    var facts: [StudentFact] = []
    /// Noticed but not certain. Shown to the student, and never used to shape an answer.
    var unsure: [StudentFact] = []
    /// What the student took away, so that Snø does not write it again.
    var declined: [String] = []

    /// On only for the AI that the student said yes to. A yes to one company is not a yes to another.
    static let key = "knowsStudent"
    static var isOn: Bool { isOn(UserDefaults.standard.string(forKey: key), for: .current) }
    static func isOn(_ consent: String?, for provider: AIProvider) -> Bool { consent == provider.rawValue }

    var isEmpty: Bool { facts.isEmpty && unsure.isEmpty }

    // MARK: The student's own changes

    @discardableResult
    mutating func write(_ text: String, topic: StudentFact.Topic, now: Date = .now) -> Bool {
        let text = Self.cleaned(text)
        guard !text.isEmpty, facts.count < Self.limit,
              !facts.contains(where: { Self.words($0.text) == Self.words(text) }) else { return false }
        facts.append(StudentFact(topic: topic, text: text, byStudent: true, added: now, confirmed: now))
        unsure.removeAll { Self.alike($0.text, text) }
        declined.removeAll { Self.alike($0, text) }
        return true
    }

    mutating func rewrite(_ id: UUID, to text: String, now: Date = .now) {
        let text = Self.cleaned(text)
        guard !text.isEmpty, let index = facts.firstIndex(where: { $0.id == id }), facts[index].text != text else { return }
        facts[index].text = text
        facts[index].byStudent = true
        facts[index].confirmed = now
    }

    /// Takes something away. What Snø wrote is not written again.
    mutating func remove(_ id: UUID) {
        for fact in (facts + unsure) where fact.id == id && !fact.byStudent { decline(fact.text) }
        facts.removeAll { $0.id == id }
        unsure.removeAll { $0.id == id }
    }

    /// The student says that something Snø was unsure of is right.
    mutating func confirm(_ id: UUID, now: Date = .now) {
        guard facts.count < Self.limit, let index = unsure.firstIndex(where: { $0.id == id }) else { return }
        var fact = unsure.remove(at: index)
        fact.byStudent = true
        fact.confirmed = now
        fact.sightings = nil
        facts.append(fact)
    }

    mutating func undo(_ change: MemoryChange) {
        switch change.kind {
        case .added:
            facts.removeAll { $0.id == change.fact.id }
            decline(change.fact.text)
        case .changed:
            guard let before = change.before, let index = facts.firstIndex(where: { $0.id == change.fact.id }) else { return }
            facts[index] = before
            decline(change.fact.text)
        case .forgotten:
            guard !facts.contains(where: { $0.id == change.fact.id }), facts.count < Self.limit else { return }
            facts.append(change.fact)
        }
    }

    mutating func forget(course: String) {
        facts.removeAll { $0.course == course }
        unsure.removeAll { $0.course == course }
    }

    private mutating func decline(_ text: String) {
        declined.removeAll { $0 == text }
        declined = Array((declined + [text]).suffix(40))
    }

    // MARK: Snø's changes

    /// Takes in what an answer wants to remember. Every step is checked here, whatever the AI says.
    /// `listed` is what the numbers in the answer stand for.
    mutating func take(_ notes: [MemoryNote], message: String, listed: [UUID], course: String, chat: String,
                       now: Date = .now) -> [MemoryChange] {
        prune(now: now)
        let asked = Self.asksToRemember(message)
        var changes: [MemoryChange] = []
        // An answer that wants to write down a lot has misunderstood.
        for note in notes.prefix(3) {
            let id = note.number.flatMap { listed.indices.contains($0 - 1) ? listed[$0 - 1] : nil }
            let quoted = Self.isSaid(note.quote, in: message)
            switch note.action {
            case .add:
                guard let topic = note.topic else { continue }
                let text = Self.cleaned(note.text)
                guard Self.mayKeep(text, asked: asked) else { continue }
                // About how it goes, a quote only counts when the student speaks of themselves. A wrong answer is no confession.
                let personal = [.trouble, .strength, .learning].contains(topic)
                let said = quoted && (!personal || asked || Self.speaksOfSelf(note.quote))
                var fact = StudentFact(topic: topic, text: text, course: note.onlyCourse && !course.isEmpty ? course : nil,
                                       added: now, confirmed: now, until: note.until)
                if let until = fact.until, until < Swedish.calendar.startOfDay(for: now) { continue }
                if said {
                    if let change = keep(fact, asked: asked, now: now) { changes.append(change) }
                } else if personal {
                    fact.sightings = []
                    if let change = notice(fact, chat: chat, now: now) { changes.append(change) }
                }
            case .seen:
                guard let id else { continue }
                if let index = facts.firstIndex(where: { $0.id == id }) {
                    facts[index].confirmed = now
                } else if let fact = unsure.first(where: { $0.id == id }),
                          let change = notice(fact, chat: chat, now: now) {
                    changes.append(change)
                }
            case .change:
                let text = Self.cleaned(note.text)
                guard let id, quoted, Self.mayKeep(text, asked: asked),
                      let index = facts.firstIndex(where: { $0.id == id }), facts[index].text != text else { continue }
                let before = facts[index]
                facts[index].text = text
                facts[index].confirmed = now
                facts[index].until = note.until
                changes.append(MemoryChange(kind: .changed, fact: facts[index], before: before))
            case .forget:
                guard let id else { continue }
                if let fact = facts.first(where: { $0.id == id }) {
                    // What Snø noticed itself it may also let go of. The rest takes the student's word.
                    let noticed = !fact.byStudent && [.trouble, .strength].contains(fact.topic)
                    guard quoted || noticed else { continue }
                    facts.removeAll { $0.id == id }
                    changes.append(MemoryChange(kind: .forgotten, fact: fact))
                } else {
                    unsure.removeAll { $0.id == id }
                }
            }
        }
        return changes
    }

    /// Keeps what the student said. Nil when it changed nothing.
    private mutating func keep(_ fact: StudentFact, asked: Bool, now: Date) -> MemoryChange? {
        if asked {
            declined.removeAll { Self.alike($0, fact.text) }
        } else if declined.contains(where: { Self.alike($0, fact.text) }) {
            return nil
        }
        unsure.removeAll { Self.alike($0.text, fact.text) }
        if let index = facts.firstIndex(where: { $0.topic == fact.topic && Self.alike($0.text, fact.text) }) {
            let before = facts[index]
            facts[index].confirmed = now
            guard Self.turnsAround(before.text, fact.text) else { return nil }
            facts[index].text = fact.text
            return MemoryChange(kind: .changed, fact: facts[index], before: before)
        }
        guard makeRoom() else { return nil }
        facts.append(fact)
        return MemoryChange(kind: .added, fact: fact)
    }

    /// Counts one more time that Snø noticed something, and keeps it when it has happened often enough.
    private mutating func notice(_ fact: StudentFact, chat: String, now: Date) -> MemoryChange? {
        guard !declined.contains(where: { Self.alike($0, fact.text) }) else { return nil }
        if let index = facts.firstIndex(where: { Self.alike($0.text, fact.text) }) {
            facts[index].confirmed = now
            return nil
        }
        let index = unsure.firstIndex { $0.id == fact.id || ($0.topic == fact.topic && Self.alike($0.text, fact.text)) }
        var seen = index.map { unsure.remove(at: $0) } ?? fact
        let sightings = (seen.sightings ?? []) + [.init(date: now, chat: chat)]
        seen.sightings = sightings
        seen.confirmed = now
        let sittings = Set(sightings.map { "\($0.chat)|\(Swedish.calendar.startOfDay(for: $0.date).timeIntervalSince1970)" })
        if sightings.count >= Self.sightingsNeeded, sittings.count >= 2, makeRoom() {
            seen.sightings = nil
            seen.added = now
            facts.append(seen)
            return MemoryChange(kind: .added, fact: seen)
        }
        unsure = Array((unsure + [seen]).suffix(Self.unsureLimit))
        return nil
    }

    /// The oldest thing Snø wrote makes way. What the student wrote never does.
    private mutating func makeRoom() -> Bool {
        guard facts.count >= Self.limit else { return true }
        guard let oldest = facts.filter({ !$0.byStudent }).min(by: { $0.confirmed < $1.confirmed }) else { return false }
        facts.removeAll { $0.id == oldest.id }
        return true
    }

    /// What has passed, or has not shown itself for a long time, goes.
    mutating func prune(now: Date = .now) {
        let today = Swedish.calendar.startOfDay(for: now)
        func days(since date: Date) -> Int {
            Swedish.calendar.dateComponents([.day], from: Swedish.calendar.startOfDay(for: date), to: today).day ?? 0
        }
        facts.removeAll { fact in
            if let until = fact.until, until < today { return true }
            return fact.topic == .trouble && !fact.byStudent && days(since: fact.confirmed) > 90
        }
        unsure.removeAll { days(since: $0.confirmed) > 45 }
    }

    // MARK: Checks

    static func cleaned(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .filter { $0 != "<" && $0 != ">" }
        return String(line.prefix(textLimit)).trimmingCharacters(in: CharacterSet(charactersIn: " .-•"))
    }

    /// Never anything to sign in with or reach someone by. What is private, only when the student asks for it.
    static func mayKeep(_ text: String, asked: Bool) -> Bool {
        guard text.count >= 3, !text.contains("@"), !text.contains("://"),
              text.filter(\.isNumber).count < 7 else { return false }
        let lower = text.lowercased()
        if ["lösenord", "password", "passcode", "pinkod", "api-nyck", "api key", "personnummer"].contains(where: lower.contains) {
            return false
        }
        let words = lower.split { !$0.isLetter }.map(String.init)
        return asked || !words.contains { word in Self.privateWords.contains { word.hasPrefix($0) } }
    }

    private static let privateWords = [
        "diagnos", "adhd", "autis", "asperg", "dyslex", "dyskalk", "depress", "deprim", "ångest", "anxiety", "panik",
        "medicin", "medicat", "sjuk", "illness", "disease", "sjukdom", "terapi", "therap", "psyk", "psych", "gravid",
        "pregnan", "missbruk", "alkohol", "alcohol", "skuld", "debt", "csn", "lön", "salary", "ekonomi", "pojkvän",
        "flickvän", "boyfriend", "girlfriend", "sambo", "skils", "divorce", "religio", "kristen", "muslim", "jude",
        "politi", "sexuell", "sexual", "homosex", "bisex",
    ]

    /// Whether the student asks for something to be kept in mind.
    static func asksToRemember(_ message: String) -> Bool {
        let text = " \(spaced(message)) "
        return ["kom ihåg", "lägg på minnet", "glöm inte att", "spara att", "remember that", "remember i", "keep in mind"]
            .contains { text.contains(" \($0) ") }
    }

    /// A quote must stand in the student's own message, or the AI made it up or read it elsewhere.
    static func isSaid(_ quote: String, in message: String) -> Bool {
        let quote = spaced(quote)
        return quote.count >= 6 && " \(spaced(message)) ".contains(" \(quote) ")
    }

    private static func speaksOfSelf(_ quote: String) -> Bool {
        !Set(spaced(quote).split(separator: " ").map(String.init))
            // "I" is an everyday preposition in Swedish.
            .isDisjoint(with: ["jag", "mig", "min", "mitt", "mina", "me", "my"] + (AppLanguage.current == .english ? ["i"] : []))
    }

    /// Lower case words with single spaces.
    static func spaced(_ text: String) -> String {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    private static let smallWords: Set<String> = [
        "och", "att", "det", "den", "de", "som", "för", "med", "är", "ett", "en", "till", "på", "av", "i", "har", "vill",
        "ha", "the", "and", "a", "an", "to", "of", "for", "with", "is", "in", "on", "wants", "has",
    ]
    private static let noWords: Set<String> = ["inte", "ej", "aldrig", "utan", "not", "never", "without", "no"]

    /// The words that carry the meaning, without endings.
    static func words(_ text: String) -> [String] {
        spaced(text).split(separator: " ").map(String.init).filter { !smallWords.contains($0) }.map { String($0.prefix(6)) }
    }

    /// Whether two texts are about the same thing.
    static func alike(_ a: String, _ b: String) -> Bool {
        let first = Set(words(a)).subtracting(noWords), second = Set(words(b)).subtracting(noWords)
        guard !first.isEmpty, !second.isEmpty else { return false }
        return Double(first.intersection(second).count) / Double(first.union(second).count) >= 0.6
    }

    /// The same words in another order, or with a no: "examples before theory" and "theory before examples".
    private static func turnsAround(_ a: String, _ b: String) -> Bool {
        let first = words(a), second = words(b)
        if Set(first).isDisjoint(with: noWords) != Set(second).isDisjoint(with: noWords) { return true }
        // What changes a goal is often a single number.
        func numbers(_ text: String) -> [String] { spaced(text).split(separator: " ").map(String.init).filter { $0.contains(where: \.isNumber) } }
        if numbers(a) != numbers(b) { return true }
        return Set(first) == Set(second) && first != second
    }
}
