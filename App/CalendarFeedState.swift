import Foundation

/// What a calendar link last gave. Kept in a file, so that it shows without a network.
struct CalendarFeed: Codable, Equatable, Sendable {
    /// Only the server, never the link.
    let host: String
    let read: Date
    let events: [FeedEvent]

    var items: [EventItem] {
        events.map { event in
            // A deadline is a moment, drawn as the half hour before it.
            let moment = event.isDeadline && !event.allDay
            return EventItem(id: "feed|\(event.id)", title: event.title, location: event.location,
                             start: moment ? event.start.addingTimeInterval(-1800) : event.start,
                             end: moment ? event.start : event.end, source: .feed, allDay: event.allDay, notes: event.notes,
                             calendarName: String(localized: "Kurskalender"), deadline: event.isDeadline ? event.start : nil)
        }
    }
}

/// The parts of the calendar link that tests replace.
struct CalendarFeedServices: Sendable {
    var client: CalendarLinkClient
    var vault: TokenVault
    var cache: URL

    static func live() -> CalendarFeedServices {
        CalendarFeedServices(client: .live(), vault: .keychain(service: "\(AppIdentity.id).calendar-link", account: "calendar-link"),
                             cache: AppIdentity.folder.appending(path: "calendar-link.json"))
    }

    static func none() -> CalendarFeedServices {
        CalendarFeedServices(client: .none, vault: .memory(),
                             cache: URL.temporaryDirectory.appending(path: "SnoTests-feed-\(UUID().uuidString).json"))
    }
}

extension AppState {
    /// Returns whether it worked. The link is saved only after it has given a calendar.
    @discardableResult
    func connectFeed(_ address: String) async -> Bool {
        guard !feedSyncing else { return false }
        guard let url = CalendarLinkClient.url(from: address), let host = url.host() else {
            feedProblem = CalendarLinkError.badAddress.errorDescription
            return false
        }
        feedSyncing = true
        defer { feedSyncing = false }
        do {
            let events = try await feedServices.client.events(at: url)
            guard feedServices.vault.save(url.absoluteString) else { throw CalendarLinkError.notSaved }
            // A yes given for something else does not cover this calendar. Snø asks again.
            calendarToClaude = nil
            keep(CalendarFeed(host: host, read: .now, events: events))
            return true
        } catch {
            feedProblem = error.localizedDescription
            return false
        }
    }

    /// Once an hour at the most, unless the student asks.
    func refreshFeed(asked: Bool = false, now: Date = .now) async {
        guard let feed, !feedSyncing, !awaitingPermissions, asked || now.timeIntervalSince(feed.read) > 3600 else { return }
        guard let url = feedServices.vault.load().flatMap(CalendarLinkClient.url) else {
            feedProblem = CalendarLinkError.refused.errorDescription
            return
        }
        feedSyncing = true
        defer { feedSyncing = false }
        do {
            let events = try await feedServices.client.events(at: url)
            // Disconnected while reading.
            guard self.feed != nil else { return }
            keep(CalendarFeed(host: feed.host, read: now, events: events))
        } catch {
            if self.feed != nil { feedProblem = error.localizedDescription }
        }
    }

    /// Forgets the link and everything it gave.
    func disconnectFeed() {
        feedServices.vault.delete()
        try? FileManager.default.removeItem(at: feedServices.cache)
        feed = nil
        handedIn = []
        feedProblem = nil
    }

    func loadFeed() {
        feed = (try? Data(contentsOf: feedServices.cache)).flatMap { try? JSONDecoder().decode(CalendarFeed.self, from: $0) }
    }

    private func keep(_ found: CalendarFeed) {
        feed = found
        feedProblem = nil
        try? FileManager.default.createDirectory(at: feedServices.cache.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(found).write(to: feedServices.cache, options: .atomic)
    }

    /// Version 1.1.0 could keep a key of its own, which nothing uses any more. It is taken away once.
    func removeOldConnection(vault: TokenVault = .keychain(service: "\(AppIdentity.id).campus", account: "campus-token"),
                             folder: URL = AppIdentity.folder) {
        let settings = ["developerUnlocked", "campusOn", "campusKeyLeft", "campusLinks", "dismissedCourses"]
        guard settings.contains(where: { defaults.object(forKey: $0) != nil }) else { return }
        vault.delete()
        try? FileManager.default.removeItem(at: folder.appending(path: "campus.json"))
        settings.forEach(defaults.removeObject)
    }
}
