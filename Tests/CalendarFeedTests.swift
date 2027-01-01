import Foundation
import Synchronization
import Testing
@testable import Sno

@MainActor @Suite struct CalendarFeedTests {
    /// As a course platform writes it, with cut lines and CRLF.
    private nonisolated static let text = [
        "BEGIN:VCALENDAR", "VERSION:2.0", "X-WR-CALNAME:Kalender",
        "BEGIN:VEVENT", "UID:event-assignment-10", "DTSTART:20270110T150000Z", "DTEND:20270110T150000Z",
        "SUMMARY:Labb 1\\, del A [Mekanik", "  1TE001]", "DESCRIPTION:Rad ett\\nRad två HEMLIG", "URL:https://skola.example.com/x",
        "BEGIN:VALARM", "DESCRIPTION:Alarm", "END:VALARM", "END:VEVENT",
        "BEGIN:VEVENT", "UID:event-assignment-11", "DTSTART;VALUE=DATE:20270112", "SUMMARY:Anmälan till tenta [Mekanik]", "END:VEVENT",
        "BEGIN:VEVENT", "UID:event-calendar-event-3", "DTSTART;TZID=\"Europe/Stockholm\":20270111T131500", "DTEND;TZID=Europe/Stockholm:20270111T150000",
        "SUMMARY:Seminarium", "LOCATION:Sal 1", "END:VEVENT",
        "BEGIN:VEVENT", "UID:event-calendar-event-4", "STATUS:CANCELLED", "DTSTART:20270111T100000Z", "SUMMARY:Inställt", "END:VEVENT",
        "BEGIN:VEVENT", "UID:trasig", "DTSTART:i morgon", "SUMMARY:Trasig", "END:VEVENT",
        "END:VCALENDAR", "",
    ].joined(separator: "\r\n")

    private final class Server: Sendable {
        let state = Mutex<(body: Data, status: Int, requests: [URLRequest])>((Data(CalendarFeedTests.text.utf8), 200, []))
        var client: CalendarLinkClient {
            CalendarLinkClient { request in
                self.state.withLock { $0.requests.append(request); return ($0.body, $0.status) }
            }
        }
    }

    private let server = Server()
    private let services: CalendarFeedServices
    private let link = "webcal://skola.example.com/feeds/calendars/user_HEMLIGT.ics"
    private let now = ISO8601DateFormatter().date(from: "2027-01-09T10:00:00Z")!

    init() {
        var services = CalendarFeedServices.none()
        services.client = server.client
        self.services = services
    }

    private func connected() async -> AppState {
        let state = AppState(store: .inMemory(), feed: services)
        state.events = []
        state.tasks = []
        // The example courses have hand-ins of their own.
        state.replaceCoursesForTesting([])
        await state.connectFeed(" \(link)\n")
        return state
    }

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    @Test func theCalendarIsReadAsItIsWritten() throws {
        let events = try CalendarText.events(in: Data(Self.text.utf8))
        #expect(events.map(\.title) == ["Labb 1, del A [Mekanik 1TE001]", "Anmälan till tenta [Mekanik]", "Seminarium"])
        #expect(events[0].notes == "Rad ett\nRad två HEMLIG" && events[0].start == date("2027-01-10T15:00:00Z"))
        #expect(events.map(\.isDeadline) == [true, true, false] && events.map(\.allDay) == [false, true, false])
        #expect(events[2].start == date("2027-01-11T12:15:00Z") && events[2].location == "Sal 1")
        #expect(Swedish.calendar.isDate(events[1].start, inSameDayAs: date("2027-01-12T12:00:00Z")))
    }

    @Test func aLetterCutInTwoIsPutTogether() throws {
        var data = Data("BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:1\r\nDTSTART:20270110T150000Z\r\nSUMMARY:Sn".utf8)
        let letter = Array("ø".utf8)
        data.append(contentsOf: [letter[0], 0x0D, 0x0A, 0x20, letter[1]])
        data.append(Data("\r\nEND:VEVENT\r\nEND:VCALENDAR".utf8))
        #expect(try CalendarText.events(in: data).map(\.title) == ["Snø"])
    }

    @Test func onlyAWholeSecureLinkIsTaken() {
        #expect(CalendarLinkClient.url(from: link)?.absoluteString == "https://skola.example.com/feeds/calendars/user_HEMLIGT.ics")
        for wrong in ["http://skola.example.com/a.ics", "skola.example.com/a.ics", "file:///etc/hosts", "https://a:b@skola.example.com/a", "https://localhost/a", ""] {
            #expect(CalendarLinkClient.url(from: wrong) == nil, "\(wrong)")
        }
    }

    @Test func deadlinesShowInTheCalendarAndAreRemindedOf() async throws {
        let state = await connected()
        #expect(state.feedProblem == nil && state.events.count == 3)
        // A new reading of the other calendar leaves them.
        state.events = []
        #expect(state.events.count == 3)
        let lab = try #require(state.events.first { $0.title.hasPrefix("Labb") })
        #expect(lab.end == lab.deadline && lab.timeText == "16:00")
        let items = Overview.items(state: state, study: nil, now: now)
        #expect(items.filter { $0.kind == .assignment }.count == 2 && !items.contains { $0.kind == .exam })
        #expect(items.first { $0.title.hasPrefix("Labb") }?.date == date("2027-01-10T15:00:00Z"))
        #expect(Reminders.plan(items, now: now).count == 2)
        // One that has passed may be handed in already, so it is not called late.
        let later = Overview.items(state: state, study: nil, now: date("2027-01-11T09:00:00Z"))
        #expect(!later.contains { $0.title.hasPrefix("Labb") || $0.overdue })
    }

    @Test func aTickedOffDeadlineIsNotRemindedOfAndCanBeTakenBack() async throws {
        let state = await connected()
        let lab = try #require(state.events.first { $0.title.hasPrefix("Labb") })
        let talk = try #require(state.events.first { $0.title == "Seminarium" })
        func titles() -> [String] { Overview.items(state: state, study: nil, now: now).map(\.title) }
        state.setHandedIn(lab.id, true)
        #expect(state.isHandedIn(lab) && !titles().contains(lab.title) && titles().contains(talk.title))
        #expect(!state.notices(now: now).contains { $0.title == lab.title })
        // Still in the calendar, and ticked at the next start.
        #expect(state.events.contains { $0.id == lab.id })
        #expect(AppState(store: .inMemory(), defaults: state.defaults, feed: services).isHandedIn(lab))
        state.setHandedIn(lab.id, false)
        #expect(titles().contains(lab.title))
        state.setHandedIn(lab.id, true)
        state.disconnectFeed()
        #expect(state.handedIn.isEmpty)
    }

    @Test func nothingIsSentToTheAIBeforeAYesAndTheLinkNever() async {
        let state = await connected()
        #expect(state.hasOwnData && state.calendarToClaude == nil)
        let sent = Mutex<[String]>([])
        for consent in [nil, true] as [Bool?] {
            state.calendarToClaude = consent
            await state.ask("Vad har jag?", study: nil, model: .sonnet, now: now) { blocks, _, _ in
                if case .text(let prompt) = blocks[0] { sent.withLock { $0.append(prompt) } }
                return "Svar"
            }
        }
        let prompts = sent.withLock { $0 }
        #expect(!prompts[0].contains("Labb") && !prompts[0].contains("Seminarium") && prompts[1].contains("Labb"))
        #expect(!prompts[1].contains("HEMLIG"))
    }

    @Test func theLinkIsKeptInTheKeychainOnlyAndForgotten() async throws {
        let state = await connected()
        #expect(server.state.withLock { $0.requests }.allSatisfy { $0.httpMethod == "GET" && $0.url?.scheme == "https" && $0.url?.host() == "skola.example.com" })
        #expect(services.vault.load()?.contains("HEMLIGT") == true)
        #expect(!String(decoding: try Data(contentsOf: services.cache), as: UTF8.self).contains("user_HEMLIGT"))
        #expect(!state.defaults.dictionaryRepresentation().values.contains { "\($0)".contains("user_HEMLIGT") })
        // Shown without a network at the next start.
        let again = AppState(store: .inMemory(), feed: services)
        #expect(again.feedEvents.count == 3)
        again.disconnectFeed()
        #expect(again.feed == nil && again.feedEvents.isEmpty && services.vault.load() == nil)
        #expect(!FileManager.default.fileExists(atPath: services.cache.path))
    }

    @Test func aFailureKeepsWhatWasReadAndAWrongPageIsNotSaved() async {
        let state = await connected()
        let calls = server.state.withLock { $0.requests.count }
        await state.refreshFeed()
        #expect(server.state.withLock { $0.requests.count } == calls)
        server.state.withLock { $0.status = 404 }
        await state.refreshFeed(asked: true)
        #expect(state.feedProblem == CalendarLinkError.refused.errorDescription && state.feedEvents.count == 3)
        server.state.withLock { $0.status = 200; $0.body = Data("<html>Logga in</html>".utf8) }
        await state.refreshFeed(asked: true)
        #expect(state.feedProblem == CalendarLinkError.notCalendar.errorDescription && state.feedEvents.count == 3)
        state.disconnectFeed()
        #expect(await state.connectFeed(link) == false)
        #expect(services.vault.load() == nil && state.feed == nil)
    }

    @Test func theKeyOfTheOldConnectionIsTakenAwayOnce() throws {
        let state = AppState(store: .inMemory())
        let folder = URL.temporaryDirectory.appending(path: "old-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "campus.json")
        try Data("{}".utf8).write(to: file)
        let vault = TokenVault.memory()
        _ = vault.save("gammal")
        state.removeOldConnection(vault: vault, folder: folder)
        // Nothing says that there was one.
        #expect(vault.load() == "gammal")
        state.defaults.set(true, forKey: "campusOn")
        state.removeOldConnection(vault: vault, folder: folder)
        #expect(vault.load() == nil && !FileManager.default.fileExists(atPath: file.path) && state.defaults.object(forKey: "campusOn") == nil)
    }
}
