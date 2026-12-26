import Foundation

/// A task written the way one says it, such as "Uppgift CAD ska in på torsdag" or "CAD due Thursday". Plain
/// rules, so that a date is never guessed by a model. Both languages are read, whatever the app runs in.
struct TaskText: Equatable {
    var title: String
    var due: Date
    var allDay = true
    var course: String?
    /// Whether the text named a day.
    var dated = false

    static func read(_ text: String, now: Date = .now, courses: [Course] = [], pastDays: Int = 0, markHandIn: Bool = true,
                     calendar: Calendar = Swedish.calendar) -> TaskText {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = calendar.startOfDay(for: now)
        func days(_ count: Int) -> Date { calendar.date(byAdding: .day, value: count, to: today)! }

        /// Removes the first match and gives its groups. Words such as "senast" in front of it go too.
        func take(_ pattern: String) -> [String]? {
            let full = "(?<![\\p{L}\\d])(?:(?:senast|till|på|innan|före|den|vid|by|on|before|at|the) +)*(?:\(pattern))(?![\\p{L}\\d])"
            let expression = try! NSRegularExpression(pattern: full, options: .caseInsensitive)
            guard let match = expression.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
                  let range = Range(match.range, in: rest) else { return nil }
            let groups = (1..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: rest).map { rest[$0].lowercased() } ?? ""
            }
            rest.replaceSubrange(range, with: " ")
            return groups
        }

        var time: (hour: Int, minute: Int)?
        if let found = take("(\\d{1,2})(?::(\\d{2}))? *([ap])\\.?m\\.?"),
           let hour = Int(found[0]), (1...12).contains(hour), (Int(found[1]) ?? 0) < 60 {
            time = (hour % 12 + (found[2] == "p" ? 12 : 0), Int(found[1]) ?? 0)
        } else if let found = take("(?:kl\\.? *|klockan +)(\\d{1,2})(?:[:.](\\d{2}))?") ?? take("(\\d{1,2}):(\\d{2})")
                    ?? take("at +(\\d{1,2})()(?![/.\\d])"),
           let hour = Int(found[0]), hour < 24, (Int(found[1]) ?? 0) < 60 {
            time = (hour, Int(found[1]) ?? 0)
        }

        var day: Date?
        let months = ["januari", "februari", "mars", "april", "maj", "juni", "juli", "augusti", "september",
                      "oktober", "november", "december"]
        let englishMonths = (Self.english + Self.english.map { String($0.prefix(3)) }).joined(separator: "|")
        /// A day and month without a year is the next time it comes.
        func upcoming(_ dayOfMonth: Int, _ month: Int) -> Date? {
            let year = calendar.component(.year, from: now)
            for candidate in [year - 1, year, year + 1] {
                let parts = DateComponents(year: candidate, month: month, day: dayOfMonth)
                if let date = calendar.date(from: parts), date >= days(-pastDays),
                   calendar.component(.day, from: date) == dayOfMonth { return date }
            }
            return nil
        }
        if take("i ?övermorgon|day after tomorrow") != nil {
            day = days(2)
        } else if take("i ?morgon|imorn|tomorrow") != nil {
            day = days(1)
        } else if take("i ?dag|i ?kväll|today|tonight") != nil {
            day = today
        } else if let found = take("om +(\\d+|en|ett|två|tre|fyra) +(dag|dagar|vecka|veckor)") {
            let count = Int(found[0]) ?? ["en": 1, "ett": 1, "två": 2, "tre": 3, "fyra": 4][found[0]] ?? 1
            day = days(min(count, 1000) * (found[1].hasPrefix("v") ? 7 : 1))
        } else if let found = take("in +(\\d+|a|an|one|two|three|four) +(days?|weeks?)") {
            let count = Int(found[0]) ?? ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4][found[0]] ?? 1
            day = days(min(count, 1000) * (found[1].hasPrefix("w") ? 7 : 1))
        } else if take("nästa vecka|next week") != nil {
            day = calendar.dateInterval(of: .weekOfYear, for: now)!.end
        } else if let found = take("(nästa +|next +)?(måndag|tisdag|onsdag|torsdag|fredag|lördag|söndag|monday|tuesday|wednesday|thursday|friday|saturday|sunday)(?:en)?") {
            let names = ["söndag", "måndag", "tisdag", "onsdag", "torsdag", "fredag", "lördag"]
            let english = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
            let wanted = (names.firstIndex(of: found[1]) ?? english.firstIndex(of: found[1])!) + 1
            var ahead = (wanted - calendar.component(.weekday, from: now) + 7) % 7
            if ahead == 0 { ahead = 7 }
            // "Nästa" means the week after this one.
            if !found[0].isEmpty, days(ahead) < calendar.dateInterval(of: .weekOfYear, for: now)!.end { ahead += 7 }
            day = days(ahead)
        } else if let found = take("(\\d{1,2})/(\\d{1,2})"), let number = Int(found[0]), let month = Int(found[1]) {
            day = upcoming(number, month)
        } else if let found = take("(\\d{1,2})(?::e)? +(\((months + months.map { String($0.prefix(3)) }).joined(separator: "|")))\\.?"),
                  let number = Int(found[0]), let month = months.firstIndex(where: { $0.hasPrefix(found[1]) }) {
            day = upcoming(number, month + 1)
        } else if let found = take("(\(englishMonths))\\.? +(\\d{1,2})(?:st|nd|rd|th)?"),
                  let month = Self.month(found[0]), let number = Int(found[1]) {
            day = upcoming(number, month)
        } else if let found = take("(\\d{1,2})(?:st|nd|rd|th)?(?: +of)? +(\(englishMonths))\\.?"),
                  let number = Int(found[0]), let month = Self.month(found[1]) {
            day = upcoming(number, month)
        }

        let handIn = take("(?:ska|skall|måste)(?: +vara)? +(?:in|lämnas(?: +in)?|inlämnad|inlämnas)") != nil
        _ = take("(?:ska|skall|måste) +(?:vara +)?(?:klar|färdig|göras(?: +klar)?)")
        let due = markHandIn && take("(?:(?:is|are) +)?due|(?:(?:must|has to|needs to) +be +)?(?:handed|turned) +in|(?:must|has to|needs to) +be +submitted") != nil

        var title = rest.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;-"))
        if let prefix = title.range(of: "^(uppgift(en)?|task):? +", options: [.regularExpression, .caseInsensitive]) {
            title.removeSubrange(prefix)
        }
        if title.isEmpty { title = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        title = title.prefix(1).uppercased() + title.dropFirst()
        if handIn || due { title = String(localized: "Lämna in: \(title)") }

        var date = day ?? today
        if let time { date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: date) ?? date }
        let course = courses.first {
            text.localizedCaseInsensitiveContains($0.name) || !$0.code.isEmpty && text.localizedCaseInsensitiveContains($0.code)
        }
        return TaskText(title: title, due: date, allDay: time == nil, course: course?.id, dated: day != nil)
    }

    private static let english = ["january", "february", "march", "april", "may", "june", "july", "august",
                                  "september", "october", "november", "december"]

    private static func month(_ name: String) -> Int? {
        english.firstIndex { $0.hasPrefix(name) }.map { $0 + 1 }
    }
}
