import Foundation

/// How much of the subscription's limits is used, read from Claude Code's `/usage` report.
struct ClaudeUsage: Equatable, Sendable {
    struct Limit: Equatable, Sendable {
        let percent: Int
        /// Nil when the reset time is written in a way Snø does not understand.
        let resets: Date?
    }

    let session: Limit?
    let week: Limit?

    /// The report is meant for people, so anything that does not match is left out rather than guessed.
    static func parse(_ report: String, now: Date = .now) -> ClaudeUsage {
        var session: Limit?, week: Limit?
        for line in report.split(separator: "\n") {
            guard let match = line.firstMatch(of: /^Current (session|week \(all models\)): (\d+)% used/),
                  let percent = Int(match.2) else { continue }
            let limit = Limit(percent: percent, resets: resetDate(in: String(line), now: now))
            if match.1 == "session" { session = limit } else { week = limit }
        }
        return ClaudeUsage(session: session, week: week)
    }

    /// Reads "resets Dec 28 at 12am (Europe/Stockholm)". The year is not given, so it is the next such date.
    private static func resetDate(in line: String, now: Date) -> Date? {
        guard let match = line.firstMatch(of: /resets ([A-Z][a-z]{2} \d{1,2}) at (\d{1,2})(:\d{2})?(am|pm) \(([^)]+)\)/),
              let zone = TimeZone(identifier: String(match.5)) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy MMM d h:mma"
        let time = "\(match.2)\(match.3.map(String.init) ?? ":00")\(match.4)"
        let year = calendar.component(.year, from: now)
        return [year, year + 1].lazy
            .compactMap { formatter.date(from: "\($0) \(match.1) \(time)") }
            .first { $0 > now.addingTimeInterval(-86_400) }
    }
}
