import Foundation

struct TickList: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    var closed: Bool?
    var permission: String?
    var kind: String?

    var isWritable: Bool { closed != true && (permission ?? "write") == "write" && kind != "NOTE" }
}

/// A task as TickTick sends it.
struct TickTask: Decodable, Sendable {
    let id: String
    let projectId: String
    var title: String?
    var dueDate: String?
    var isAllDay: Bool?
    var timeZone: String?
    var priority: Int?
    var completedTime: String?
    var kind: String?
    var assigneeUsername: String?
}

struct TickMember: Decodable, Sendable {
    let username: String
    var isSelf: Bool?

    enum CodingKeys: String, CodingKey {
        case username
        case isSelf = "self"
    }
}

enum TickTickError: LocalizedError, Equatable {
    case badToken, unreachable, unexpected

    var errorDescription: String? {
        switch self {
        case .badToken: String(localized: "TickTick godtar inte nyckeln. Skapa en ny och koppla igen.")
        case .unreachable: String(localized: "TickTick gick inte att nå. Det du ser är från förra hämtningen.")
        case .unexpected: String(localized: "TickTick svarade på ett oväntat sätt. Ingenting ändrades.")
        }
    }
}

/// The few calls Snø makes: read lists and tasks, create a task, and complete one.
struct TickTickClient: Sendable {
    var send: @Sendable (URLRequest) async throws -> (Data, Int)

    static let host = "api.ticktick.com"
    /// The most tasks TickTick returns in one answer.
    static let limit = 200

    static func live() -> TickTickClient {
        /// The key must not follow a redirect anywhere, and a write must not be repeated elsewhere.
        final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
            func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                            newRequest request: URLRequest) async -> URLRequest? { nil }
        }
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)
        return TickTickClient { request in
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    static let none = TickTickClient { _ in throw TickTickError.unreachable }

    func lists(token: String) async throws -> [TickList] {
        try decode(await call("GET", "project", token: token))
    }

    func openTasks(token: String) async throws -> [TickTask] {
        try decode(await call("POST", "task/filter", token: token, body: ["status": [0]]))
    }

    func completedTasks(since: Date, until: Date, token: String) async throws -> [TickTask] {
        let body = ["startDate": Self.string(since), "endDate": Self.string(until)]
        return try decode(await call("POST", "task/completed", token: token, body: body))
    }

    func members(of list: String, token: String) async throws -> [TickMember] {
        try decode(await call("GET", "project/\(try Self.escaped(list))/members", token: token))
    }

    func assign(_ task: RemoteTask, to username: String, token: String) async throws {
        let body = ["projectId": task.projectId, "taskId": task.id, "assigneeUsername": username]
        _ = try await call("POST", "task/assign", token: token, body: body)
    }

    private static func escaped(_ id: String) throws -> String {
        guard let safe = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { throw TickTickError.unexpected }
        return safe
    }

    func create(title: String, list: String, due: Date?, allDay: Bool, token: String) async throws -> TickTask {
        var body: [String: Any] = ["title": title, "projectId": list]
        if let due {
            let day = allDay ? Swedish.calendar.startOfDay(for: due) : due
            body["startDate"] = Self.string(day)
            body["dueDate"] = Self.string(day)
            body["isAllDay"] = allDay
            body["timeZone"] = Swedish.calendar.timeZone.identifier
        }
        return try decode(await call("POST", "task", token: token, body: body))
    }

    func complete(_ task: RemoteTask, token: String) async throws {
        _ = try await call("POST", "project/\(try Self.escaped(task.projectId))/task/\(try Self.escaped(task.id))/complete",
                           token: token)
    }

    private func call(_ method: String, _ path: String, token: String, body: [String: Any]? = nil) async throws -> Data {
        guard let url = URL(string: "https://\(Self.host)/open/v1/\(path)") else { throw TickTickError.unexpected }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let answer: (Data, Int)
        do { answer = try await send(request) } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw TickTickError.unreachable
        }
        switch answer.1 {
        case 200, 201: return answer.0
        case 401, 403: throw TickTickError.badToken
        default: throw TickTickError.unexpected
        }
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw TickTickError.unexpected }
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = format
        return formatter
    }

    static func string(_ date: Date) -> String { formatter("yyyy-MM-dd'T'HH:mm:ssZ").string(from: date) }

    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        return formatter("yyyy-MM-dd'T'HH:mm:ssZ").date(from: text)
            ?? formatter("yyyy-MM-dd'T'HH:mm:ss.SSSZ").date(from: text)
    }

    /// The due date to show. A whole day is the day it is in the task's own time zone, wherever the Mac is.
    static func due(of task: TickTask, calendar: Calendar = Swedish.calendar) -> Date? {
        guard let date = date(task.dueDate) else { return nil }
        guard task.isAllDay == true else { return date }
        var own = calendar
        if let zone = task.timeZone.flatMap(TimeZone.init(identifier:)) { own.timeZone = zone }
        return calendar.date(from: own.dateComponents([.year, .month, .day], from: date))
    }
}
