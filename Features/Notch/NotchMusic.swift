import AppKit

/// What Spotify or Music is playing. Both tell the whole Mac when it changes, which needs no permission.
/// Only the buttons ask for one.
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

    var track: Track?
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
        track = nil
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
