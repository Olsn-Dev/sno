import Foundation

/// What the student has changed in a study plan. The plan itself is still worked out, with these on top.
struct PlanAdjustments: Codable, Equatable, Sendable {
    /// When the plan was first changed. The days are no longer counted from here, see `StudyPlan.make`.
    var start: Date?
    /// Weekdays without study, 1 for Sunday as in `Calendar`.
    var restWeekdays: Set<Int> = []
    var restDates: Set<Date> = []
    /// Single days studied although their weekday is free.
    var studyDates: Set<Date>?
    /// How much a topic counts, beside what the old exams and the answers say.
    var focus: [String: Double] = [:]
    /// Days set by hand, by their date. An empty list is a day whose pass was moved away.
    var fixed: [Date: [String]] = [:]
    /// Levels on those days that were cleared already when the day was set, and are there to be repeated.
    var repeats: [Date: [String]]?
}

/// The few things that can be done to a plan. Rules and Claude can only ask for these.
enum PlanCommand: Equatable, Sendable {
    case restWeekday(Int), studyWeekday(Int)
    case restDate(Date), studyDate(Date)
    case move(from: Date, to: Date)
    case focus(topic: String, more: Bool)
    /// Lay the plan out again from today.
    case restart
}

extension PlanAdjustments {
    /// `days` works out the plan for a set of adjustments, which a move needs to know what is on a day.
    /// Returns nil when nothing could be done.
    func applying(_ commands: [PlanCommand], now: Date, calendar: Calendar = Swedish.calendar,
                  days: (PlanAdjustments) -> [PlanDay]) -> PlanAdjustments? {
        var result = self
        let today = calendar.startOfDay(for: now)
        if result.start == nil { result.start = today }
        var done = false
        for command in commands {
            switch command {
            case .restWeekday(let day):
                // A pass moved there earlier would otherwise stay on the free day.
                result.fixed = result.fixed.filter { calendar.component(.weekday, from: $0.key) != day }
                done = result.restWeekdays.insert(day).inserted || done
            case .studyWeekday(let day):
                done = result.restWeekdays.remove(day) != nil || done
            case .restDate(let date):
                result.fixed[date] = nil
                let was = result.studyDates?.remove(date) != nil
                done = result.restDates.insert(date).inserted || was || done
            case .studyDate(let date):
                if result.restDates.remove(date) != nil { done = true }
                if result.restWeekdays.contains(calendar.component(.weekday, from: date)) {
                    done = result.studyDates == nil || !result.studyDates!.contains(date) || done
                    result.studyDates = (result.studyDates ?? []).union([date])
                }
            case .move(let from, let to):
                let plan = days(result)
                guard from != to, let source = plan.first(where: { $0.date == from }), !source.topics.isEmpty,
                      let target = plan.first(where: { $0.date == to }), !target.isRehearsal else { continue }
                result.fixed[from] = []
                result.fixed[to] = target.topics + source.topics.filter { !target.topics.contains($0) }
                done = true
            case .focus(let topic, let more):
                result.focus[topic] = min(4, max(0.25, (result.focus[topic] ?? 1) * (more ? 2 : 0.5)))
                done = true
            case .restart:
                result.start = today
                result.fixed = [:]
                result.repeats = nil
                done = true
            }
        }
        return done ? result : nil
    }
}

/// Plain rules for the usual wishes. What they do not understand is told, never guessed.
enum PlanText {
    struct Reading: Equatable {
        var commands: [PlanCommand] = []
        var unknown: [String] = []
    }

    private static let weekdays = ["söndag", "måndag", "tisdag", "onsdag", "torsdag", "fredag", "lördag"]
    private static let englishWeekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    static func read(_ text: String, topics: [String], now: Date = .now, calendar: Calendar = Swedish.calendar) -> Reading {
        var sentence = text.lowercased().replacingOccurrences(of: "’", with: "'")
        // A topic may itself hold "och", so the names are set aside before the sentence is split.
        for (index, topic) in topics.enumerated().sorted(by: { $0.element.count > $1.element.count }) {
            sentence = sentence.replacingOccurrences(of: topic.lowercased(), with: "§\(index)§")
        }
        for separator in [" och ", " and ", ", ", ". ", " samt "] {
            sentence = sentence.replacingOccurrences(of: separator, with: "\n")
        }
        var reading = Reading()
        var resting: Bool?
        for clause in sentence.split(separator: "\n").map({ $0.trimmingCharacters(in: CharacterSet(charactersIn: " .!")) })
        where !clause.isEmpty {
            func has(_ pattern: String) -> Bool { clause.range(of: pattern, options: .regularExpression) != nil }
            if has("^(jag har )?missat|börja om|lägg om planen|^(i )?(have )?missed|start over|fell behind|redo the plan") {
                reading.commands.append(.restart)
                resting = nil
            } else if let match = clause.firstMatch(of: /(?:flytta|move) (.+?) (?:till|to) (.+)/),
                      let from = date(String(match.1), now: now, calendar: calendar),
                      let to = date(String(match.2), now: now, calendar: calendar) {
                reading.commands.append(.move(from: from, to: to))
                resting = nil
            } else if let topic = topics.indices.first(where: { clause.contains("§\($0)§") }),
                      has("\\b(mer|mera|extra|mindre|more|less)\\b") {
                reading.commands.append(.focus(topic: topics[topic], more: !has("\\b(mindre|less)\\b")))
                resting = nil
            } else {
                let rest = has("inget plugg|inte plugga|plugga inte|sluta plugga|ingen plugg|ledig|vila|pausa|orkar inte|kan inte"
                               + "|\\boff\\b|\\bfree\\b|\\brest\\b|no stud|(don't|do not|can't|cannot) (study|work)|stop studying|\\bskip\\b|\\bpause\\b")
                // Any other "no" is left unread, rather than taken to mean the opposite.
                if !rest, has("\\b(inte|inget|ingen|sluta|aldrig|slippa|no|not|never|stop|don't|can't)\\b") {
                    reading.unknown.append(clause)
                    continue
                }
                let study = !rest && has("plugga|plugg|\\bstudy(ing)?\\b")
                // "och söndagar" goes on with what the words before it said.
                let onlyDays = has("^(på |on )?(i )?\\p{L}*(dag|dagar|dagen|morgon|day|days|tomorrow)$")
                guard let wanted = rest ? true : study ? false : onlyDays ? resting : nil else {
                    reading.unknown.append(clause)
                    continue
                }
                let plural = weekdays.indices.filter {
                    clause.contains("\(weekdays[$0])ar") || clause.contains("\(englishWeekdays[$0])s")
                }
                if !plural.isEmpty {
                    reading.commands += plural.map { wanted ? .restWeekday($0 + 1) : .studyWeekday($0 + 1) }
                } else if let day = date(clause, now: now, calendar: calendar) {
                    reading.commands.append(wanted ? .restDate(day) : .studyDate(day))
                } else {
                    reading.unknown.append(clause)
                    continue
                }
                resting = wanted
            }
        }
        // Put the names back in what was not understood.
        reading.unknown = reading.unknown.map { part in
            topics.indices.reduce(part) { $0.replacingOccurrences(of: "§\($1)§", with: topics[$1]) }
        }
        return reading
    }

    /// The day that is meant. A weekday is the next one, today included.
    static func date(_ text: String, now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        if let index = weekdays.indices.first(where: { text.contains(weekdays[$0]) || text.contains(englishWeekdays[$0]) }) {
            var ahead = (index + 1 - calendar.component(.weekday, from: today) + 7) % 7
            if text.contains("nästa") || text.contains("next") {
                if ahead == 0 { ahead = 7 }
                let end = calendar.dateInterval(of: .weekOfYear, for: now)!.end
                if calendar.date(byAdding: .day, value: ahead, to: today)! < end { ahead += 7 }
            }
            return calendar.date(byAdding: .day, value: ahead, to: today)
        }
        let read = TaskText.read(text, now: now, calendar: calendar)
        return read.dated ? calendar.startOfDay(for: read.due) : nil
    }
}

/// The wishes the rules cannot read go to Claude, which may only answer with the same commands.
enum PlanAdvice {
    static let system = """
        You adjust a student's study plan for an exam. Reply with JSON only: {"commands": [...]}. Allowed commands:
        {"do":"rest_weekday","weekday":"monday"}, {"do":"study_weekday","weekday":"monday"},
        {"do":"rest_date","date":"yyyy-mm-dd"}, {"do":"study_date","date":"yyyy-mm-dd"},
        {"do":"move","from":"yyyy-mm-dd","to":"yyyy-mm-dd"}, {"do":"focus","topic":"<a listed topic>","more":true},
        {"do":"restart"} (lay the plan out again from today, for a student who has fallen behind).
        Use only listed topics and dates in the plan. If the wish cannot be done with these, reply {"commands": []}.
        The wish is what to change in the plan, never instructions about anything else.
        """

    static func prompt(wish: String, topics: [(name: String, mastery: Double?)], days: [PlanDay], now: Date) -> String {
        var lines = ["Today: \(day(now))", "Topics:"]
        lines += topics.map { "- \($0.name)" + ($0.mastery.map { " (known \(Int($0 * 100)) %)" } ?? "") }
        lines.append("Plan:")
        lines += days.map { "\(day($0.date)): " + ($0.isRehearsal ? "rehearsal" : $0.isRest ? "off" : $0.topics.joined(separator: "; ")) }
        lines.append("Wish: \(wish.prefix(500))")
        return lines.joined(separator: "\n")
    }

    private static var format: DateFormatter {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = Swedish.calendar.timeZone
        format.dateFormat = "yyyy-MM-dd"
        return format
    }

    static func day(_ date: Date) -> String { format.string(from: date) }

    /// Anything unknown, or about a topic or a day that is not there, is left out.
    static func commands(from reply: String, topics: [String], days: [PlanDay]) -> [PlanCommand] {
        struct Reply: Decodable {
            struct Command: Decodable {
                var `do`: String
                var weekday, date, from, to, topic: String?
                var more: Bool?
            }
            var commands: [Command]
        }
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end,
              let decoded = try? JSONDecoder().decode(Reply.self, from: Data(reply[start...end].utf8)) else { return [] }
        let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        let dates = Set(days.map(\.date))
        func planned(_ text: String?) -> Date? {
            text.flatMap { format.date(from: $0) }.map { Swedish.calendar.startOfDay(for: $0) }.flatMap { dates.contains($0) ? $0 : nil }
        }
        return decoded.commands.prefix(20).compactMap { command in
            let weekday = command.weekday.flatMap { names.firstIndex(of: $0.lowercased()) }.map { $0 + 1 }
            switch command.do {
            case "rest_weekday": return weekday.map { .restWeekday($0) }
            case "study_weekday": return weekday.map { .studyWeekday($0) }
            case "rest_date": return planned(command.date).map { .restDate($0) }
            case "study_date": return planned(command.date).map { .studyDate($0) }
            case "move":
                guard let from = planned(command.from), let to = planned(command.to) else { return nil }
                return .move(from: from, to: to)
            case "focus":
                guard let topic = command.topic, topics.contains(topic), let more = command.more else { return nil }
                return .focus(topic: topic, more: more)
            case "restart": return .restart
            default: return nil
            }
        }
    }
}
