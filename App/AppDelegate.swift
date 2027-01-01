import AppKit

/// What has to happen also when the main window is closed and Snø only sits at the notch.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var state: AppState?
    private var study: StudyStore?
    private var notch: NotchController?
    private var observers: [NSObjectProtocol] = []
    private var openMain: (() -> Void)?
    private var refreshing: Task<Void, Never>?
    private var counting: Task<Void, Never>?

    /// Called by the app once its data is there. Not under tests.
    func start(state: AppState, study: StudyStore?) {
        guard self.state == nil else { return }
        self.state = state
        self.study = study
        notch = NotchController(state: state, study: study)
    }

    /// The way back to the main window, which only a view can give.
    func setOpenMain(_ open: @escaping () -> Void) {
        openMain = open
        notch?.model.openMain = {
            open()
            NSApp.activate()
        }
    }

    func setNotch(_ on: Bool) { notch?.set(on) }

    static func quitsWithItsWindow(notchOn: Bool) -> Bool { !notchOn }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        Self.quitsWithItsWindow(notchOn: state?.notchOn == true)
    }

    /// A click in the Dock. The window at the notch counts as a visible one, so macOS would not bring back
    /// the main window by itself.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let main = sender.windows.contains { !($0 is NotchPanel) && $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized) }
        guard !main, notch != nil, let openMain else { return true }
        openMain()
        return false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A sleeping Mac is not study time.
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.state?.pauseFocus() }
            })
        observers.append(NotificationCenter.default.addObserver(
            forName: CalendarClient.changed, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in await self?.state?.refreshCalendar() }
            })
        setNotch(state?.notchOn == true)
        Connection.watch()
        // Here and not in a window, so that study time goes on when the main window is closed.
        counting = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard let state = self?.state else { continue }
                let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                                                                   eventType: CGEventType(rawValue: ~0)!)
                state.tickStudy(idle: idle, test: state.studySession.flatMap { self?.study?.tests[$0.courseKey] })
            }
        }
        // So that Snø does not speak of what has been ticked off elsewhere while the window is closed.
        refreshing = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                if self?.state?.notchOn == true { await self?.state?.refreshTickTick() }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard let state else { return }
        // The sitting under way waits, with its clock and its halfway test.
        state.pauseStudy(test: state.studySession.flatMap { study?.tests[$0.courseKey] })
        state.logFocus()
    }
}
