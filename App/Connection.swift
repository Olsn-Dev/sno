import Network
import Synchronization

/// Whether the Mac is online, so that a failed question is not blamed on the limit.
enum Connection {
    private static let down = Mutex(false)
    private static let monitor = NWPathMonitor()

    /// Started once by the app. Until it has said otherwise the Mac counts as online, also in tests.
    static func watch() {
        monitor.pathUpdateHandler = { path in down.withLock { $0 = path.status == .unsatisfied } }
        monitor.start(queue: .global(qos: .utility))
    }

    static var isOffline: Bool { down.withLock { $0 } }
}
