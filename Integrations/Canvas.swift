import Foundation
import Security

/// Reads the student's own courses from Canvas. Only ever sends GET requests, over https, and the access
/// token only to the one host the student typed.
struct CanvasAssignment: Codable, Sendable, Equatable {
    let id: Int
    let title: String
    let due: Date?
    let submitted: Bool
    let graded: Bool
    let grade: String?
}

struct CanvasCourse: Codable, Sendable, Equatable {
    let id: Int
    let name: String
    let code: String
    let grade: String?
    var assignments: [CanvasAssignment] = []
    var announcements: [String] = []

    var key: String { "canvas:\(id)" }
}

struct CanvasSnapshot: Codable, Sendable, Equatable {
    let host: String
    let synced: Date
    let courses: [CanvasCourse]
}

struct CanvasFile: Identifiable, Sendable, Equatable {
    let id: Int
    let name: String
    let size: Int
    let url: URL
}

enum CanvasError: LocalizedError, Equatable {
    case badAddress, notCanvas, expired, forbidden, unreachable, tooLarge, unexpected

    var errorDescription: String? {
        switch self {
        case .badAddress: String(localized: "Skriv adressen till Studium så som den står i webbläsaren.")
        case .notCanvas: String(localized: "Adressen verkar inte vara Canvas, så nyckeln skickades inte dit.")
        case .expired: String(localized: "Nyckeln gäller inte. Den kan ha gått ut eller återkallats. Skapa en ny i Studium.")
        case .forbidden: String(localized: "Studium ger inte åtkomst till det här.")
        case .unreachable: String(localized: "Studium gick inte att nå. Det senast hämtade visas.")
        case .tooLarge: String(localized: "Filen är för stor.")
        case .unexpected: String(localized: "Studium svarade på ett oväntat sätt.")
        }
    }
}

struct CanvasClient: Sendable {
    var transport: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    static let maxFileSize = 100_000_000

    /// Used by tests, so that they never reach the network.
    static let none = CanvasClient { _ in throw CanvasError.unreachable }

    static func live() -> CanvasClient {
        let session = URLSession(configuration: .ephemeral, delegate: RedirectGuard(), delegateQueue: nil)
        return CanvasClient { request in
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw CanvasError.unexpected }
            return (data, response)
        }
    }

    /// The host of an address such as `https://skola.instructure.com/courses/1`. Nil unless it can be https.
    static func host(from address: String) -> String? {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !text.contains("://") { text = "https://" + text }
        guard let parts = URLComponents(string: text), parts.scheme == "https", parts.user == nil, parts.port == nil,
              let host = parts.host, host.contains("."), !host.hasSuffix(".") else { return nil }
        return host
    }

    /// A redirect to another host, such as a file store, must not get the token.
    static func redirected(_ request: URLRequest, from original: URL?) -> URLRequest? {
        guard request.url?.scheme == "https" else { return nil }
        var request = request
        if request.url?.host() != original?.host() { request.setValue(nil, forHTTPHeaderField: "Authorization") }
        return request
    }

    private func send(_ url: URL, host: String, token: String?) async throws -> (Data, HTTPURLResponse) {
        guard url.scheme == "https" else { throw CanvasError.unexpected }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "GET"
        if let token, url.host() == host { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        do {
            return try await transport(request)
        } catch let error as CanvasError {
            throw error
        } catch {
            throw CanvasError.unreachable
        }
    }

    private static func check(_ response: HTTPURLResponse) throws {
        switch response.statusCode {
        case 200..<300: return
        case 401: throw CanvasError.expired
        case 403, 404: throw CanvasError.forbidden
        default: throw CanvasError.unexpected
        }
    }

    private static func url(_ host: String, _ path: String, _ query: [(String, String)] = []) throws -> URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = host
        parts.path = path
        if !query.isEmpty { parts.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
        guard let url = parts.url else { throw CanvasError.badAddress }
        return url
    }

    /// All pages of a list. Entries that cannot be read, such as courses closed by date, are skipped.
    private func list<Item: Decodable>(_ type: Item.Type, host: String, token: String, path: String,
                                       query: [(String, String)] = []) async throws -> [Item] {
        var next: URL? = try Self.url(host, path, query + [("per_page", "100")])
        var items: [Item] = []
        var pages = 0
        while let url = next, pages < 20 {
            let (data, response) = try await send(url, host: host, token: token)
            try Self.check(response)
            guard let found = try? Self.decoder.decode([Lossy<Item>].self, from: data) else { throw CanvasError.unexpected }
            items += found.compactMap(\.value)
            next = Self.nextPage(response.value(forHTTPHeaderField: "Link"), host: host)
            pages += 1
        }
        return items
    }

    static func nextPage(_ link: String?, host: String) -> URL? {
        for part in (link ?? "").split(separator: ",") where part.contains("rel=\"next\"") {
            guard let start = part.firstIndex(of: "<"), let end = part.firstIndex(of: ">"), start < end,
                  let url = URL(string: String(part[part.index(after: start)..<end])),
                  url.scheme == "https", url.host() == host else { return nil }
            return url
        }
        return nil
    }

    /// Asked without the token first, so that a mistyped address never receives it.
    func verify(host: String) async throws {
        let (_, response) = try await send(try Self.url(host, "/api/v1/users/self"), host: host, token: nil)
        guard response.statusCode == 401,
              response.value(forHTTPHeaderField: "Content-Type")?.contains("json") == true else { throw CanvasError.notCanvas }
    }

    func snapshot(host: String, token: String, now: Date = .now) async throws -> CanvasSnapshot {
        let found = try await list(CourseReply.self, host: host, token: token, path: "/api/v1/courses",
                                   query: [("enrollment_state", "active"), ("include[]", "total_scores")])
        var courses: [CanvasCourse] = []
        for reply in found {
            guard let name = reply.name else { continue }
            let grade = reply.enrollments?.compactMap { $0.computedCurrentGrade }.first
            var course = CanvasCourse(id: reply.id, name: name, code: reply.courseCode ?? "", grade: grade)
            do {
                course.assignments = try await list(AssignmentReply.self, host: host, token: token,
                                                    path: "/api/v1/courses/\(reply.id)/assignments",
                                                    query: [("include[]", "submission")]).map(\.assignment)
            } catch CanvasError.forbidden {}
            do {
                course.announcements = try await list(AnnouncementReply.self, host: host, token: token,
                                                      path: "/api/v1/courses/\(reply.id)/discussion_topics",
                                                      query: [("only_announcements", "true")]).prefix(5).map(\.title)
            } catch CanvasError.forbidden {}
            courses.append(course)
        }
        return CanvasSnapshot(host: host, synced: now, courses: courses)
    }

    /// The PDFs of a course. Teachers can close the file list, and then the modules are searched instead.
    func files(course: Int, host: String, token: String) async throws -> [CanvasFile] {
        var replies: [FileReply]
        do {
            replies = try await list(FileReply.self, host: host, token: token, path: "/api/v1/courses/\(course)/files",
                                     query: [("content_types[]", "application/pdf")])
        } catch CanvasError.forbidden {
            replies = []
            let modules = try await list(ModuleReply.self, host: host, token: token,
                                         path: "/api/v1/courses/\(course)/modules")
            for module in modules {
                let items = try await list(ModuleItemReply.self, host: host, token: token,
                                           path: "/api/v1/courses/\(course)/modules/\(module.id)/items")
                for id in items.filter({ $0.type == "File" }).compactMap(\.contentId) {
                    let url = try Self.url(host, "/api/v1/courses/\(course)/files/\(id)")
                    let (data, response) = try await send(url, host: host, token: token)
                    if response.statusCode == 200, let file = try? Self.decoder.decode(FileReply.self, from: data) {
                        replies.append(file)
                    }
                }
            }
        }
        var seen: Set<Int> = []
        return replies.compactMap { reply in
            guard reply.lockedForUser != true, reply.displayName.lowercased().hasSuffix(".pdf"),
                  let url = reply.url.flatMap(URL.init(string:)), seen.insert(reply.id).inserted else { return nil }
            return CanvasFile(id: reply.id, name: reply.displayName, size: reply.size ?? 0, url: url)
        }
    }

    func download(_ file: CanvasFile, host: String, token: String) async throws -> Data {
        guard file.size <= Self.maxFileSize else { throw CanvasError.tooLarge }
        let (data, response) = try await send(file.url, host: host, token: token)
        try Self.check(response)
        guard data.count <= Self.maxFileSize else { throw CanvasError.tooLarge }
        return data
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private struct Lossy<Item: Decodable>: Decodable {
        let value: Item?
        init(from decoder: Decoder) throws { value = try? Item(from: decoder) }
    }

    private struct CourseReply: Decodable {
        struct Enrollment: Decodable { let computedCurrentGrade: String? }
        let id: Int
        let name: String?
        let courseCode: String?
        let enrollments: [Enrollment]?
    }

    private struct AssignmentReply: Decodable {
        struct Submission: Decodable {
            let workflowState: String?
            let grade: String?
            let submittedAt: Date?
        }
        let id: Int
        let name: String
        let dueAt: Date?
        let submission: Submission?

        var assignment: CanvasAssignment {
            let graded = submission?.workflowState == "graded"
            return CanvasAssignment(id: id, title: name, due: dueAt,
                                    submitted: submission?.submittedAt != nil, graded: graded,
                                    grade: graded ? submission?.grade : nil)
        }
    }

    private struct AnnouncementReply: Decodable { let title: String }
    private struct ModuleReply: Decodable { let id: Int }
    private struct ModuleItemReply: Decodable {
        let type: String
        let contentId: Int?
    }
    private struct FileReply: Decodable {
        let id: Int
        let displayName: String
        let size: Int?
        let url: String?
        let lockedForUser: Bool?
    }
}

private final class RedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        CanvasClient.redirected(request, from: task.originalRequest?.url)
    }
}

/// Where the access token is kept: the macOS keychain, never synced, never in UserDefaults or a file.
struct TokenVault: Sendable {
    var load: @Sendable () -> String?
    var save: @Sendable (String) -> Bool
    var delete: @Sendable () -> Void

    static func keychain(service: String = "\(AppIdentity.id).canvas", account: String = "canvas-token") -> TokenVault {
        @Sendable func query() -> [CFString: Any] {
            [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
        }
        return TokenVault(load: {
            var found: CFTypeRef?
            let search = query().merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
            guard SecItemCopyMatching(search as CFDictionary, &found) == errSecSuccess,
                  let data = found as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }, save: { token in
            SecItemDelete(query() as CFDictionary)
            let item = query().merging([kSecValueData: Data(token.utf8)]) { $1 }
            return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
        }, delete: {
            SecItemDelete(query() as CFDictionary)
        })
    }

    /// Used by tests.
    static func memory() -> TokenVault {
        final class Box: @unchecked Sendable { var token: String? }
        let box = Box()
        return TokenVault(load: { box.token }, save: { box.token = $0; return true }, delete: { box.token = nil })
    }
}
