import Foundation

/// A task written the way one says it, such as "Uppgift CAD ska in på torsdag". Plain rules, so that a date
/// is never guessed by a model.
struct TaskText: Equatable {
    var title: String
    var due: Date
    var allDay = true
    var course: String?
    /// Whether the text named a day.
    var dated = false

    static func read(_ text: String, now: Date = .now, courses: [Course] = [], pastDays: Int = 0,
                     calendar: Calendar = Swedish.calendar) -> TaskText {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = calendar.startOfDay(for: now)
        func days(_ count: Int) -> Date { calendar.date(byAdding: .day, value: count, to: today)! }

        /// Removes the first match and gives its groups. Words such as "senast" in front of it go too.
        func take(_ pattern: String) -> [String]? {
            let full = "(?<![\\p{L}\\d])(?:(?:senast|till|på|innan|före|den|vid) +)*(?:\(pattern))(?![\\p{L}\\d])"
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
        if let found = take("(?:kl\\.? *|klockan +)(\\d{1,2})(?:[:.](\\d{2}))?") ?? take("(\\d{1,2}):(\\d{2})"),
           let hour = Int(found[0]), hour < 24, (Int(found[1]) ?? 0) < 60 {
            time = (hour, Int(found[1]) ?? 0)
        }

        var day: Date?
        let months = ["januari", "februari", "mars", "april", "maj", "juni", "juli", "augusti", "september",
                      "oktober", "november", "december"]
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
        if take("i ?övermorgon") != nil {
            day = days(2)
        } else if take("i ?morgon|imorn") != nil {
            day = days(1)
        } else if take("i ?dag|i ?kväll") != nil {
            day = today
        } else if let found = take("om +(\\d+|en|ett|två|tre|fyra) +(dag|dagar|vecka|veckor)") {
            let count = Int(found[0]) ?? ["en": 1, "ett": 1, "två": 2, "tre": 3, "fyra": 4][found[0]] ?? 1
            day = days(min(count, 1000) * (found[1].hasPrefix("v") ? 7 : 1))
        } else if take("nästa vecka") != nil {
            day = calendar.dateInterval(of: .weekOfYear, for: now)!.end
        } else if let found = take("(nästa +)?(måndag|tisdag|onsdag|torsdag|fredag|lördag|söndag)(?:en)?") {
            let names = ["söndag", "måndag", "tisdag", "onsdag", "torsdag", "fredag", "lördag"]
            let wanted = names.firstIndex(of: found[1])! + 1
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
        }

        let handIn = take("(?:ska|skall|måste)(?: +vara)? +(?:in|lämnas(?: +in)?|inlämnad|inlämnas)") != nil
        _ = take("(?:ska|skall|måste) +(?:vara +)?(?:klar|färdig|göras(?: +klar)?)")

        var title = rest.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;-"))
        if let prefix = title.range(of: "^uppgift(en)?:? +", options: [.regularExpression, .caseInsensitive]) {
            title.removeSubrange(prefix)
        }
        if title.isEmpty { title = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        title = title.prefix(1).uppercased() + title.dropFirst()
        if handIn { title = String(localized: "Lämna in: \(title)") }

        var due = day ?? today
        if let time { due = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: due) ?? due }
        let course = courses.first {
            text.localizedCaseInsensitiveContains($0.name) || !$0.code.isEmpty && text.localizedCaseInsensitiveContains($0.code)
        }
        return TaskText(title: title, due: due, allDay: time == nil, course: course?.id, dated: day != nil)
    }
}
