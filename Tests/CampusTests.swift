import Foundation
import Testing
@testable import Sno

/// A made up Campus. Nothing here reaches the network or the keychain.
private final class FakeCampus: @unchecked Sendable {
    var requests: [URLRequest] = []
    var status = 200
    var offline = false
    var filesClosed = false
    var code = "1TE"

    var client: CampusClient { CampusClient { [self] request in try respond(request) } }

    private func respond(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        if offline { throw URLError(.notConnectedToInternet) }
        let url = request.url!
        var headers = ["Content-Type": "application/json"]
        var answer = status
        var body = "[]"
        if request.value(forHTTPHeaderField: "Authorization") == nil {
            answer = 401
        } else {
            switch url.path() {
            case "/api/v1/courses" where !(url.query() ?? "").contains("page=2"):
                headers["Link"] = "<https://skola.example.com/api/v1/courses?page=2>; rel=\"next\""
                body = #"[{"id":1,"name":"Mekanik","course_code":""# + code + #"","enrollments":[{"computed_current_grade":"4"}]},{"id":9,"access_restricted_by_date":true}]"#
            case "/api/v1/courses":
                body = #"[{"id":2,"name":"Reglerteknik","course_code":"1RT"}]"#
            case "/api/v1/courses/1/assignments":
                body = #"[{"id":10,"name":"Labb","due_at":"2027-01-10T22:59:00Z","submission":{"workflow_state":"unsubmitted"}},{"id":11,"name":"Utan datum","due_at":null,"submission":{"workflow_state":"graded","grade":"G","submitted_at":"2026-12-01T10:00:00Z"}}]"#
            case "/api/v1/courses/1/discussion_topics":
                body = #"[{"title":"Salen är ändrad"}]"#
            case "/api/v1/courses/1/files":
                if filesClosed { answer = 403 }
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
        return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: answer, httpVersion: nil, headerFields: headers)!)
    }
}

@MainActor @Suite struct CampusTests {
    private let fake = FakeCampus()
    private let services: CampusServices
    private let store = CourseStore.inMemory()

    init() {
        var services = CampusServices.none()
        services.client = fake.client
        self.services = services
    }

    private func connected(material: Set<String> = []) async -> AppState {
        let state = AppState(store: store, campus: services)
        state.setMaterialCourses(material)
        await state.connectCampus(address: "https://skola.example.com/courses/1", token: " hemlig ")
        return state
    }

    @Test func coursesReplaceTheDemoOnesButNeverThoseWithFiles() async {
        let own = store.add(name: "Egen kurs", code: "")!
        let kept = MockData.courses[0].id
        let state = await connected(material: [kept])
        #expect(state.campusProblem == nil)
        #expect(Set(state.courses.map(\.id)) == ["campus:1", "campus:2", own, kept])
        let course = state.courses.first { $0.id == "campus:1" }!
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
        #expect(CampusClient.redirected(redirect, from: original)?.value(forHTTPHeaderField: "Authorization") == nil)
        redirect.url = URL(string: "http://skola.example.com/x")
        #expect(CampusClient.redirected(redirect, from: original) == nil)
        #expect(CampusClient.nextPage("<https://evil.example.net/p2>; rel=\"next\"", host: "skola.example.com") == nil)
        #expect(CampusClient.host(from: "http://skola.example.com") == nil)
        #expect(CampusClient.host(from: "a@skola.example.com") == nil)
    }

    @Test func aDeadlineSurvivesARefreshAndAnExpiredTokenKeepsTheCache() async {
        let state = await connected()
        state.events = []
        #expect(state.events.map(\.title) == ["Inlämning: Labb"])
        fake.status = 401
        await state.syncCampus()
        #expect(state.campusProblem == CampusError.expired.errorDescription && state.courses.count == 2)
        fake.offline = true
        let offline = AppState(store: store, campus: services)
        #expect(offline.courses.first { $0.id == "campus:1" }?.assignments.count == 1)
        offline.disconnectCampus()
        #expect(services.vault.load() == nil && offline.campus == nil)
        #expect(!offline.courses.contains { $0.id.hasPrefix("campus:") })
    }

    @Test func aRemovedCourseStaysRemoved() async {
        let state = await connected()
        state.deleteCourse("campus:2")
        await state.syncCampus()
        #expect(state.courses.map(\.id) == ["campus:1"])
    }

    @Test func filesComeFromTheModulesWhenTheListIsClosed() async throws {
        let state = await connected()
        #expect(try await state.campusFiles(courseKey: "campus:1").map(\.name) == ["Tenta.pdf"])
        fake.filesClosed = true
        #expect(try await state.campusFiles(courseKey: "campus:1").map(\.name) == ["Föreläsning.pdf"])
    }

    @Test func nothingFromCampusIsSentBeforeAYes() async {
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

    @Test func aCampusCourseShowsInTheStudentsOwnWithTheSameCode() async throws {
        fake.code = "1TE001-VT27"
        let own = try #require(store.add(name: "Min mekanik", code: "1te001"))
        let state = await connected()
        #expect(Set(state.courses.map(\.id)) == [own, "campus:2"])
        let course = try #require(state.courses.first { $0.id == own })
        #expect(course.name == "Min mekanik" && course.assignments.map(\.title) == ["Labb"] && course.grade == "4")
        #expect(state.campusDeadlines.map(\.location) == ["Min mekanik"])
        // What comes from Campus needs a yes before it is sent, also in a course of the student's own.
        let now = ISO8601DateFormatter().date(from: "2027-01-08T10:00:00Z")!
        let items = Overview.items(state: state, study: nil, now: now).filter { $0.title == "Labb" || $0.title == String(localized: "Inlämning: \("Labb")") }
        #expect(!items.isEmpty && items.allSatisfy(\.fromCalendar))
        // On its own, back again and hidden, and a new sync changes none of it.
        state.placeCampus("campus:1", in: "campus:1")
        await state.syncCampus()
        #expect(Set(state.courses.map(\.id)) == [own, "campus:1", "campus:2"])
        #expect(state.courses.first { $0.id == own }?.assignments.isEmpty == true)
        state.placeCampus("campus:1", in: own)
        await state.syncCampus()
        #expect(Set(state.courses.map(\.id)) == [own, "campus:2"])
        state.placeCampus("campus:1", in: nil)
        await state.syncCampus()
        #expect(Set(state.courses.map(\.id)) == [own, "campus:2"] && state.campusDeadlines.isEmpty)
    }

    @Test func removingTheOwnCourseDoesNotBringItBackFromCampus() async throws {
        fake.code = "1TE001"
        let own = try #require(store.add(name: "Min mekanik", code: "1TE001"))
        let state = await connected()
        state.deleteCourse(own)
        await state.syncCampus()
        #expect(state.courses.map(\.id) == ["campus:2"])
    }

    @Test func turningItOffTakesAwayTheKeyAndWhatWasFetched() async throws {
        let own = try #require(store.add(name: "Egen kurs", code: ""))
        let state = await connected()
        state.campusOn = true
        #expect(services.vault.load() == "hemlig" && FileManager.default.fileExists(atPath: services.cache.path))
        // The key is in the keychain only.
        #expect(!String(decoding: try Data(contentsOf: services.cache), as: UTF8.self).contains("hemlig"))
        #expect(!state.defaults.dictionaryRepresentation().values.contains { "\($0)".contains("hemlig") })
        state.turnOffCampus()
        #expect(services.vault.load() == nil && !FileManager.default.fileExists(atPath: services.cache.path))
        #expect(!state.campusOn && state.campusKeyLeft && state.campusLinks.isEmpty)
        #expect(state.courses.contains { $0.id == own } && !state.courses.contains { $0.id.hasPrefix("campus:") })
    }

    @Test func nothingIsOnWithoutTheCode() {
        let state = AppState(store: store, campus: services)
        #expect(!state.developerUnlocked && !state.campusOn && !CampusFilesSheet.available)
        let digest = DeveloperAccess.hash("provkod")
        #expect(DeveloperAccess.opens(" provkod ", digest: digest))
        #expect(!DeveloperAccess.opens("Provkod", digest: digest) && !DeveloperAccess.opens("", digest: digest))
        #expect(!DeveloperAccess.opens("provkod"))
    }
}
