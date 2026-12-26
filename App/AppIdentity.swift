import Foundation

/// The build being worked on has its own bundle id, and therefore its own settings, data and Keychain items,
/// so that trying things never touches the app in daily use.
enum AppIdentity {
    static let id = Bundle.main.bundleIdentifier ?? "dev.olsn.sno"
    static let folder = URL.applicationSupportDirectory
        .appending(path: id == "dev.olsn.sno" ? "Sno" : "Sno-\(id.split(separator: ".").last ?? "test")",
                   directoryHint: .isDirectory)
}
