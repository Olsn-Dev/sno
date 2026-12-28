import AppKit

/// What Spotify or Music is playing. Both tell the whole Mac when it changes, which needs no permission.
/// The cover's colours and the buttons ask one permission, and hearing the sound asks another.
@MainActor @Observable
final class NotchMusic {
    enum Player: String, CaseIterable, Sendable {
        case spotify = "com.spotify.client"
        case music = "com.apple.Music"

        var name: String { self == .spotify ? "Spotify" : String(localized: "Musik") }
        var notification: Notification.Name {
            Notification.Name(self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo")
        }
    }

    struct Track: Equatable, Sendable {
        let player: Player
        let title: String
        let artist: String
        let playing: Bool
    }

    enum Command: String {
        case playPause = "playpause", next = "next track", previous = "previous track"
    }

    var track: Track? {
        didSet {
            if Self.song(track) != Self.song(oldValue) { fetchTints() }
            // The bars stay while one player takes over from the other.
            if listeners > 0, track?.player != oldValue?.player { tap() }
        }
    }
    /// The colours of the cover, empty until it is read.
    var tints: [NotchArtwork.Tint] = []
    @ObservationIgnored let sound = NotchTap()
    @ObservationIgnored private var listeners = 0
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var fetching: Task<Void, Never>?
    var playing: Bool { track?.playing == true }
    /// Set when macOS does not let Snø steer the player.
    var refused = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// Nil when nothing is playing or paused any more.
    nonisolated static func track(from info: [AnyHashable: Any], player: Player) -> Track? {
        guard let state = info["Player State"] as? String, state != "Stopped",
              let title = info["Name"] as? String, !title.isEmpty else { return nil }
        return Track(player: player, title: title, artist: info["Artist"] as? String ?? "", playing: state == "Playing")
    }

    /// A player that stops or pauses only takes away what it showed itself.
    nonisolated static func shown(after new: Track?, from player: Player, before: Track?) -> Track? {
        if let new, new.playing || before == nil || before?.player == player || before?.playing == false { return new }
        return before?.player == player ? nil : before
    }

    nonisolated private static func song(_ track: Track?) -> [String] {
        track.map { [$0.player.rawValue, $0.title, $0.artist] } ?? []
    }

    private func fetchTints() {
        fetching?.cancel()
        guard let player = track?.player, !NSRunningApplication.runningApplications(withBundleIdentifier: player.rawValue).isEmpty
        else { return tints = [] }
        fetching = Task {
            var found = await NotchArtwork.load(player)
            // The cover is not always there the moment the song changes.
            if found.isEmpty, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                found = await NotchArtwork.load(player)
            }
            if !Task.isCancelled { tints = found }
        }
    }

    /// Bars are on the screen. Two can be for a moment, while one menu turns into another.
    func listen() {
        listeners += 1
        if listeners == 1 { tap() }
    }

    private func tap() {
        listening?.cancel()
        sound.stop()
        guard let player = track?.player else { return }
        listening = Task {
            // The player may not have opened its sound yet, and a tap made before the permission was given,
            // or before the sound moved elsewhere, stays silent. So a silent one is made again, less and less often.
            var wait = 3
            var running = false
            while !Task.isCancelled {
                if running, sound.levels != nil {
                    wait = 3
                } else {
                    running = sound.start(bundleID: player.rawValue)
                }
                try? await Task.sleep(for: .seconds(wait))
                if sound.levels == nil { wait = min(wait * 2, 30) }
            }
        }
    }

    func stopListening() {
        listeners = max(0, listeners - 1)
        guard listeners == 0 else { return }
        listening?.cancel()
        sound.stop()
    }

    func start() {
        guard observers.isEmpty else { return }
        for player in Player.allCases {
            observers.append(DistributedNotificationCenter.default().addObserver(
                forName: player.notification, object: nil, queue: .main) { [weak self] note in
                let track = Self.track(from: note.userInfo ?? [:], player: player)
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.track = Self.shown(after: track, from: player, before: self.track)
                }
            })
        }
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let quit = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                if quit == self?.track?.player.rawValue { self?.track = nil }
            }
        })
    }

    func stop() {
        for observer in observers {
            DistributedNotificationCenter.default().removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observers = []
        listeners = 0
        track = nil
        listening?.cancel()
        sound.stop()
    }

    func send(_ command: Command) {
        guard let player = track?.player,
              // Telling a player that is not running would start it.
              !NSRunningApplication.runningApplications(withBundleIdentifier: player.rawValue).isEmpty else { return }
        let script = "tell application id \"\(player.rawValue)\" to \(command.rawValue)"
        Task {
            let refused = await Task.detached {
                let process = Process()
                process.executableURL = URL(filePath: "/usr/bin/osascript")
                process.arguments = ["-e", script]
                let errors = Pipe()
                process.standardError = errors
                guard (try? process.run()) != nil else { return false }
                let complaint = errors.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                return String(decoding: complaint, as: UTF8.self).contains("-1743")
            }.value
            self.refused = refused
        }
    }
}
