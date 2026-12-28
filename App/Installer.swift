import AppKit
import CryptoKit

/// Replaces the running app with a newer release. The checks show that the download arrived whole and is this
/// app in the announced version. They cannot show who built it, since Snø is not signed by Apple.
enum Installer {
    enum Problem: LocalizedError {
        case download, damaged, wrongApp, replace

        var errorDescription: String? {
            switch self {
            case .download: String(localized: "Nedladdningen misslyckades.")
            case .damaged: String(localized: "Filen stämmer inte med den som publicerades. Ingenting har ändrats.")
            case .wrongApp: String(localized: "Filen innehåller inte den väntade versionen av Snø. Ingenting har ändrats.")
            case .replace: String(localized: "Appen kunde inte bytas ut. Ladda ner den från GitHub i stället.")
            }
        }
    }

    /// Not from a place macOS has made read-only, and only where the app's folder can be written.
    static var canInstall: Bool {
        let app = Bundle.main.bundleURL
        return !app.path.contains("/AppTranslocation/")
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    @MainActor
    static func install(_ release: Release) async throws {
        guard let zip = await Updates.download(release) else { throw Problem.download }
        try await replace(Bundle.main.bundleURL, with: zip, release: release,
                          identifier: AppIdentity.id, current: Updates.currentVersion)
        // Only the file that was just fetched, and its folder if nothing else is in it.
        try? FileManager.default.removeItem(at: zip)
        removeIfEmpty(zip.deletingLastPathComponent())
        relaunch(Bundle.main.bundleURL)
    }

    /// A folder that holds nothing but what Finder puts there itself. Anything else keeps it.
    static func removeIfEmpty(_ folder: URL) {
        let files = FileManager.default
        guard files.fileExists(atPath: folder.path),
              let found = try? files.contentsOfDirectory(atPath: folder.path),
              found.allSatisfy({ $0 == ".DS_Store" }) else { return }
        try? files.removeItem(at: folder)
    }

    static func matches(_ data: Data, digest: String?) -> Bool {
        digest == "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Everything is checked in a folder of its own before the app is touched.
    static func replace(_ app: URL, with zip: URL, release: Release, identifier: String, current: String) async throws {
        guard let data = try? Data(contentsOf: zip), matches(data, digest: release.digest) else { throw Problem.damaged }
        let files = FileManager.default
        guard let folder = try? files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                          appropriateFor: app, create: true) else { throw Problem.replace }
        defer { try? files.removeItem(at: folder) }
        guard await Updates.run(URL(filePath: "/usr/bin/ditto"), ["-x", "-k", zip.path, folder.path])?.status == 0,
              let found = try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .first(where: { $0.pathExtension == "app" }),
              await Updates.run(URL(filePath: "/usr/bin/codesign"), ["--verify", "--deep", "--strict", found.path])?.status == 0
        else { throw Problem.damaged }
        let info = NSDictionary(contentsOf: found.appending(path: "Contents/Info.plist"))
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        guard info?["CFBundleIdentifier"] as? String == identifier, release.version.drop(while: { $0 == "v" }) == version,
              Updates.isNewer(version, than: current) else { throw Problem.wrongApp }
        // Keeps the old app until the new one is in place.
        do {
            _ = try files.replaceItemAt(app, withItemAt: found)
        } catch {
            throw Problem.replace
        }
    }

    /// A small shell waits until this app has quit and then opens the new one. The paths are passed as
    /// arguments, never made part of the command.
    @MainActor
    static func relaunch(_ app: URL) {
        let helper = Process()
        helper.executableURL = URL(filePath: "/bin/sh")
        helper.arguments = ["-c", "while /bin/kill -0 \"$0\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$1\"",
                            String(ProcessInfo.processInfo.processIdentifier), app.path]
        try? helper.run()
        NSApp.terminate(nil)
    }
}
