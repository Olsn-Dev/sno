import Foundation
import Testing
@testable import Sno

/// A made up Canvas. Nothing here reaches the network or the keychain.
private final class FakeCanvas: @unchecked Sendable {
    var requests: [URLRequest] = []
    var status = 200
    var offline = false
    var filesClosed = false

    var client: CanvasClient { CanvasClient { [self] request in try respond(request) } }

    private func respond(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        if offline { throw URLError(.notConnectedToInternet) }
        let url = request.url!
        var headers = ["Content-Type": "application/json"]
        var code = status
        var body = "[]"
        if request.value(forHTTPHeaderField: "Authorization") == nil {
            code = 401
        } else {
            switch url.path() {
            case "/api/v1/courses" where !(url.query() ?? "").contains("page=2"):
                headers["Link"] = "<https://skola.example.com/api/v1/courses?page=2>; rel=\"next\""
                body = #"[{"id":1,"name":"Mekanik","course_code":"1TE","enrollments":[{"computed_current_grade":"4"}]},{"id":9,"access_restricted_by_date":true}]"#
            case "/api/v1/courses":
                body = #"[{"id":2,"name":"Reglerteknik","course_code":"1RT"}]"#
            case "/api/v1/courses/1/assignments":
                body = #"[{"id":10,"name":"Labb","due_at":"2027-01-10T22:59:00Z","submission":{"workflow_state":"unsubmitted"}},{"id":11,"name":"Utan datum","due_at":null,"submission":{"workflow_state":"graded","grade":"G","submitted_at":"2026-12-01T10:00:00Z"}}]"#
            case "/api/v1/courses/1/discussion_topics":
                body = #"[{"title":"Salen är ändrad"}]"#
            case "/api/v1/courses/1/files":
                if filesClosed { code = 403 }
                body = #"[{"id":5,"display_name":"Tenta.pdf","size":10,"url":"https://skola.example.com/files/5/download"},{"id":6,"display_name":"Låst.pdf","locked_for_user":true,"url":"https://skola.example.com/files/6"}]"#
            case "/api/v1/courses/1/modules":
                body = #"[{"id":3}]"#
            case "/api/v1/courses/1/modules/3/items":
                body = #"[{"type":"Page"},{"type":"File","content_id":7}]"#
            case "/api/v1/courses/1/files/7":
                body = #"{"id":7,"display_name":"Föreläsning.pdf","size":3,"url":"https://skola.example.com/files/7/download"}"#
            default: break
            }
        }
        return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: headers)!)
    }
}

@MainActor @Suite struct CanvasTests {
    private let fake = FakeCanvas()
    private let services: CanvasServices
    private let store = CourseStore.inMemory()

    init() {
        var services = CanvasServices.none()
        services.client = fake.client
        self.services = services
    }

    private func connected(material: Set<String> = []) async -> AppState {
        let state = AppState(store: store, canvas: services)
        state.setMaterialCourses(material)
        await state.connectCanvas(address: "https://skola.example.com/courses/1", token: " hemlig ")
        return state
    }

    @Test func coursesReplaceTheDemoOnesButNeverThoseWithFiles() async {
        let own = store.add(name: "Egen kurs", code: "")!
        let kept = MockData.courses[0].id
        let state = await connected(material: [kept])
        #expect(state.canvasProblem == nil)
        #expect(Set(state.courses.map(\.id)) == ["canvas:1", "canvas:2", own, kept])
        let course = state.courses.first { $0.id == "canvas:1" }!
        #expect(course.grade == "4" && course.announcements == ["Salen är ändrad"] && course.progress == 0.5)
        #expect(course.assignments.map(\.title) == ["Labb"])
        // Nothing made up stays on a demo course with files.
        #expect(state.courses.first { $0.id == kept }!.assignments.isEmpty)
    }

    @Test func theTokenOnlyGoesToTheTypedHostAndOnlyToRead() async {
        _ = await connected()
        #expect(fake.requests.first?.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(fake.requests.allSatisfy { $0.httpMethod == "GET" && $0.url?.scheme == "https" })
        #expect(fake.requests.allSatisfy { $0.url?.host() == "skola.example.com" && !$0.url!.absoluteString.contains("hemlig") })
        var redirect = URLRequest(url: URL(string: "https://files.example.net/x")!)
        redirect.setValue("Bearer hemlig", forHTTPHeaderField: "Authorization")
        let original = URL(string: "https://skola.example.com/files/5")
        #expect(CanvasClient.redirected(redirect, from: original)?.value(forHTTPHeaderField: "Authorization") == nil)
        redirect.url = URL(string: "http://skola.example.com/x")
        #expect(CanvasClient.redirected(redirect, from: original) == nil)
        #expect(CanvasClient.nextPage("<https://evil.example.net/p2>; rel=\"next\"", host: "skola.example.com") == nil)
        #expect(CanvasClient.host(from: "http://skola.example.com") == nil)
        #expect(CanvasClient.host(from: "a@skola.example.com") == nil)
    }

    @Test func aDeadlineSurvivesARefreshAndAnExpiredTokenKeepsTheCache() async {
        let state = await connected()
        state.events = []
        #expect(state.events.map(\.title) == ["Inlämning: Labb"])
        fake.status = 401
        await state.syncCanvas()
        #expect(state.canvasProblem == CanvasError.expired.errorDescription && state.courses.count == 2)
        fake.offline = true
        let offline = AppState(store: store, canvas: services)
        #expect(offline.courses.first { $0.id == "canvas:1" }?.assignments.count == 1)
        offline.disconnectCanvas()
        #expect(services.vault.load() == nil && offline.canvas == nil)
        #expect(!offline.courses.contains { $0.id.hasPrefix("canvas:") })
    }

    @Test func aRemovedCourseStaysRemoved() async {
        let state = await connected()
        state.deleteCourse("canvas:2")
        await state.syncCanvas()
        #expect(state.courses.map(\.id) == ["canvas:1"])
    }

    @Test func filesComeFromTheModulesWhenTheListIsClosed() async throws {
        let state = await connected()
        #expect(try await state.canvasFiles(courseKey: "canvas:1").map(\.name) == ["Tenta.pdf"])
        fake.filesClosed = true
        #expect(try await state.canvasFiles(courseKey: "canvas:1").map(\.name) == ["Föreläsning.pdf"])
    }

    @Test func nothingFromCanvasIsSentBeforeAYes() async {
        let state = await connected()
        let now = ISO8601DateFormatter().date(from: "2027-01-08T10:00:00Z")!
        #expect(state.hasOwnData && state.calendarToClaude == nil)
        final class Sent: @unchecked Sendable { var prompts: [String] = [] }
        let sent = Sent()
        for consent in [nil, true] as [Bool?] {
            state.calendarToClaude = consent
            await state.ask("Vad har jag?", study: nil, model: .sonnet, now: now) { blocks, _, _ in
                if case .text(let prompt) = blocks[0] { sent.prompts.append(prompt) }
                return "Svar"
            }
        }
        #expect(!sent.prompts[0].contains("Labb") && sent.prompts[1].contains("Labb"))
        #expect(!sent.prompts[1].contains("Salen"))
    }
}
