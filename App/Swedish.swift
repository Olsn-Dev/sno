import Foundation

/// Fixed rules in both languages: 24h, weeks start on Monday, Europe/Stockholm. Only the words for days and
/// months follow the app's language.
enum Swedish {
    // British rather than American English: a 24-hour clock, and the day before the month.
    static let locale = Locale(identifier: AppLanguage.current == .english ? "en_GB" : "sv_SE")
    static let timeZone = TimeZone(identifier: "Europe/Stockholm")!
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.locale = locale
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        return calendar
    }()

    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone)
            .hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }

    /// "December 2026", or both months when the week lies in two: "Dec 2026 – jan 2027".
    static func months(of week: [Date], short: Bool = false) -> String {
        guard let first = week.first, let last = week.last else { return "" }
        func name(_ date: Date, _ width: Date.FormatStyle.Symbol.Month) -> String {
            string(date, .dateTime.month(width)).replacing(".", with: "")
        }
        let years = [first, last].map { String(calendar.component(.year, from: $0)) }
        let text = if calendar.isDate(first, equalTo: last, toGranularity: .month) {
            "\(name(first, short ? .abbreviated : .wide)) \(years[0])"
        } else if short {
            "\(name(first, .abbreviated)) – \(name(last, .abbreviated))"
        } else if years[0] == years[1] {
            "\(name(first, .abbreviated)) – \(name(last, .abbreviated)) \(years[1])"
        } else {
            "\(name(first, .abbreviated)) \(years[0]) – \(name(last, .abbreviated)) \(years[1])"
        }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static func string(_ date: Date, _ style: Date.FormatStyle) -> String {
        var style = style
        style.locale = locale
        style.timeZone = timeZone
        return date.formatted(style)
    }

    /// Monday–Sunday of the week containing `date`.
    static func week(of date: Date) -> [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)!.start
        return (0..<7).map { calendar.date(byAdding: .day, value: $0, to: start)! }
    }
}

/// Hours as shown on the pages: with one decimal, or whole when the student has asked for that.
enum Hours {
    static let key = "wholeHours"

    static func text(_ hours: Double, whole: Bool = UserDefaults.standard.bool(forKey: key)) -> String {
        hours.formatted(.number.precision(.fractionLength(0...(whole ? 0 : 1))).locale(Swedish.locale))
    }
}
