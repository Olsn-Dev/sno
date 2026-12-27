import AppKit

/// Lets the student mark a part of the screen, with the same tool as ⌘⇧4.
enum ScreenRegion {
    enum Outcome: Equatable {
        case picture(Data)
        /// Esc, or nothing marked.
        case cancelled
        /// macOS has not said yes to screen recording.
        case notAllowed
    }

    static func pick() async -> Outcome {
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            return .notAllowed
        }
        let file = URL.temporaryDirectory.appending(path: "sno-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        let tool = Process()
        tool.executableURL = URL(filePath: "/usr/sbin/screencapture")
        tool.arguments = ["-i", "-x", file.path]
        let started = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            tool.terminationHandler = { _ in done.resume(returning: true) }
            do { try tool.run() } catch {
                tool.terminationHandler = nil
                done.resume(returning: false)
            }
        }
        guard started, let data = try? Data(contentsOf: file) else { return .cancelled }
        return .picture(data)
    }
}
