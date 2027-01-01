import Foundation

/// An event or a deadline read from a calendar link.
struct FeedEvent: Codable, Equatable, Sendable {
    let id: String
    let title: String
    let location: String
    let notes: String
    let start: Date
    let end: Date
    let allDay: Bool
    /// The last time to hand something in, as opposed to something to go to.
    let isDeadline: Bool
}

enum CalendarLinkError: LocalizedError, Equatable {
    case badAddress, notCalendar, refused, unreachable, tooLarge, notSaved

    var errorDescription: String? {
        switch self {
        case .badAddress: String(localized: "Klistra in hela länken. Den börjar med https:// eller webcal://.")
        case .notCalendar: String(localized: "Länken går inte till en kalender. Kopiera länken till kalenderflödet.")
        case .refused: String(localized: "Länken gäller inte längre. Kopiera en ny och koppla igen.")
        case .unreachable: String(localized: "Kalendern gick inte att nå. Det senast hämtade visas.")
        case .tooLarge: String(localized: "Kalendern är för stor.")
        case .notSaved: String(localized: "Länken gick inte att spara i Nyckelhanteraren.")
        }
    }
}

/// Reads a calendar behind a private link. Whoever has the link can read the calendar, so it is treated as a key: it
/// is sent to its own server only, over https, and is never part of a message, a log or a backup.
struct CalendarLinkClient: Sendable {
    var send: @Sendable (URLRequest) async throws -> (Data, Int)

    static let maxSize = 10_000_000

    /// Used by tests, so that they never reach the network.
    static let none = CalendarLinkClient { _ in throw CalendarLinkError.unreachable }

    static func live() -> CalendarLinkClient {
        final class HTTPSOnly: NSObject, URLSessionTaskDelegate, Sendable {
            func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                            newRequest request: URLRequest) async -> URLRequest? { request.url?.scheme == "https" ? request : nil }
        }
        let session = URLSession(configuration: .ephemeral, delegate: HTTPSOnly(), delegateQueue: nil)
        return CalendarLinkClient { request in
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    /// Nil unless it is a whole link that can be read over https. `webcal` is how calendar apps write the same thing.
    static func url(from address: String) -> URL? {
        guard var parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), ["https", "webcal", "webcals"].contains(scheme),
              parts.user == nil, parts.password == nil, let host = parts.host, host.contains(".") else { return nil }
        parts.scheme = "https"
        return parts.url
    }

    func events(at url: URL) async throws -> [FeedEvent] {
        guard url.scheme == "https" else { throw CalendarLinkError.badAddress }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "GET"
        let data: Data, status: Int
        do { (data, status) = try await send(request) } catch { throw CalendarLinkError.unreachable }
        switch status {
        case 200..<300: break
        case 401, 403, 404, 410: throw CalendarLinkError.refused
        default: throw CalendarLinkError.unreachable
        }
        guard data.count <= Self.maxSize else { throw CalendarLinkError.tooLarge }
        return try await Task.detached { try CalendarText.events(in: data) }.value
    }
}

/// The parts of the iCalendar format (RFC 5545) that course platforms write. Rules for repeating events are not read,
/// so only the first of those shows.
enum CalendarText {
    private struct Line {
        let name: String
        let parameters: [String: String]
        let value: String
    }

    static func events(in data: Data) throws -> [FeedEvent] {
        let lines = unfolded(data).split(whereSeparator: \.isNewline)
        guard let first = lines.first, first.trimmingCharacters(in: .whitespaces.union(["\u{FEFF}"])).uppercased() == "BEGIN:VCALENDAR"
        else { throw CalendarLinkError.notCalendar }
        var events: [FeedEvent] = []
        var seen: Set<String> = []
        var fields: [String: Line]?
        // An alarm inside an event has a description of its own.
        var inner = 0
        for text in lines {
            guard let line = line(text) else { continue }
            switch (line.name, line.value.uppercased()) {
            case ("BEGIN", "VEVENT"): fields = [:]; inner = 0
            case ("END", "VEVENT"):
                if let found = fields.flatMap(event), seen.insert(found.id).inserted { events.append(found) }
                fields = nil
            case ("BEGIN", _): inner += 1
            case ("END", _): inner = max(0, inner - 1)
            default: if inner == 0, fields?[line.name] == nil { fields?[line.name] = line }
            }
        }
        return events
    }

    /// Long lines are cut with a line break and a space, which may fall in the middle of a letter.
    private static func unfolded(_ data: Data) -> String {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(data.count)
        let all = [UInt8](data)
        var index = 0
        while index < all.count {
            let length = all[index] == 0x0A ? 1 : all[index] == 0x0D && index + 1 < all.count && all[index + 1] == 0x0A ? 2 : 0
            if length > 0, index + length < all.count, [0x20, 0x09].contains(all[index + length]) {
                index += length + 1
            } else {
                bytes.append(all[index])
                index += 1
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Such as `DTSTART;TZID=Europe/Stockholm:20270110T130000`. A quoted parameter may hold a colon.
    private static func line(_ text: Substring) -> Line? {
        var quoted = false
        guard let colon = text.indices.first(where: { index in
            if text[index] == "\"" { quoted.toggle() }
            return text[index] == ":" && !quoted
        }) else { return nil }
        let head = text[..<colon].split(separator: ";")
        guard let name = head.first else { return nil }
        var parameters: [String: String] = [:]
        for part in head.dropFirst() {
            let pair = part.split(separator: "=", maxSplits: 1)
            if pair.count == 2 { parameters[pair[0].uppercased()] = pair[1].trimmingCharacters(in: ["\""]) }
        }
        return Line(name: name.uppercased(), parameters: parameters, value: String(text[text.index(after: colon)...]))
    }

    private static func event(_ fields: [String: Line]) -> FeedEvent? {
        guard fields["STATUS"]?.value.uppercased() != "CANCELLED", let from = fields["DTSTART"], let (start, allDay) = date(from)
        else { return nil }
        let title = plain(fields["SUMMARY"]?.value ?? "")
        let uid = fields["UID"]?.value ?? title
        var end = fields["DTEND"].flatMap(date)?.date ?? start
        // A deadline has no length: it says so in its name, or it ends when it starts.
        let isDeadline = uid.lowercased().contains("assignment") || !allDay && end <= start
        if end <= start { end = allDay ? Swedish.calendar.date(byAdding: .day, value: 1, to: start)! : start }
        return FeedEvent(id: "\(uid)|\(Int(start.timeIntervalSince1970))", title: String(title.prefix(300)),
                         location: String(plain(fields["LOCATION"]?.value ?? "").prefix(300)),
                         notes: String(plain(fields["DESCRIPTION"]?.value ?? "").prefix(4000)),
                         start: start, end: end, allDay: allDay, isDeadline: isDeadline)
    }

    /// A day, a time in UTC, or a time in a named or else the student's own time zone.
    private static func date(_ line: Line) -> (date: Date, allDay: Bool)? {
        guard let match = line.value.wholeMatch(of: /(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z?))?/) else { return nil }
        var calendar = Swedish.calendar
        var parts = DateComponents(year: Int(match.1), month: Int(match.2), day: Int(match.3))
        if let hour = match.4, let minute = match.5, let second = match.6 {
            parts.hour = Int(hour); parts.minute = Int(minute); parts.second = Int(second)
            if match.7 == "Z" { calendar.timeZone = .gmt }
            else if let zone = line.parameters["TZID"].flatMap(TimeZone.init(identifier:)) { calendar.timeZone = zone }
        }
        return calendar.date(from: parts).map { ($0, match.4 == nil) }
    }

    private static func plain(_ text: String) -> String {
        var result = ""
        var escaped = false
        for letter in text {
            if escaped {
                result.append(letter == "n" || letter == "N" ? "\n" : letter)
                escaped = false
            } else if letter == "\\" {
                escaped = true
            } else {
                result.append(letter)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
