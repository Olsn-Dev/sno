import Foundation

/// Fixed locale rules: Swedish, 24h, weeks start on Monday, Europe/Stockholm.
enum Swedish {
    static let locale = Locale(identifier: "sv_SE")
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
