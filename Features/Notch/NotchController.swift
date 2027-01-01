import AppKit
import SwiftUI

/// A window that never takes the keyboard from the app the student is working in.
final class NotchPanel: NSPanel {
    /// Only while there is a field to write in.
    var takesKeys = false
    override var canBecomeKey: Bool { takesKeys }
    override var canBecomeMain: Bool { false }
    /// Without this macOS pushes it down below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// So that the first click works although the window is not the active one.
private final class FirstClickHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Puts Snø at the notch and takes it away again, and opens the menu when the mouse rests there.
@MainActor
final class NotchController {
    private let state: AppState
    private let study: StudyStore?
    let model: NotchModel
    private let nudger: NotchNudger
    private var panel: NotchPanel?
    private var geometry: NotchGeometry?
    private var monitors: [Any] = []
    private var screenWatch: NSObjectProtocol?
    private var opening: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private var following: Task<Void, Never>?
    /// What the drag pasteboard held when the button went down, so that only a new drag counts.
    private var dragCount = 0
    #if DEBUG
    /// `-notchPreview menu` as a launch argument holds the menu open, for screenshots. With the path of a
    /// picture and `-notchPreviewCourses YES` or not, it holds what is read from it.
    private let preview = UserDefaults.standard.string(forKey: "notchPreview")
    #else
    private let preview: String? = nil
    #endif
    private var held: Bool { preview != nil }

    init(state: AppState, study: StudyStore?) {
        self.state = state
        self.study = study
        model = NotchModel(state: state, study: study)
        nudger = NotchNudger(state: state, study: study, model: model)
        model.nudger = nudger
        nudger.shape = { [weak self] in self?.shape ?? .zero }
    }

    func set(_ on: Bool) {
        if on { show() } else { hide() }
    }

    private func show() {
        guard panel == nil else { return }
        let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        self.panel = panel
        place()
        let mouse: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: mouse) { [weak self] _ in
                MainActor.assumeIsolated { self?.mouseMoved() }
            },
            NSEvent.addLocalMonitorForEvents(matching: mouse) { [weak self] event in
                MainActor.assumeIsolated { self?.mouseMoved() }
                return event
            },
        ].compactMap { $0 }
        screenWatch = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        if let down = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.dragCount = NSPasteboard(name: .drag).changeCount }
        }) { monitors.append(down) }
        // And the same for presses in Snø's own windows, which the global monitor does not see.
        if let own = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.dragCount = NSPasteboard(name: .drag).changeCount }
            return event
        }) { monitors.append(own) }
        dragCount = NSPasteboard(name: .drag).changeCount
        watch()
        nudger.start()
        model.music.start()
        if preview == "menu" {
            model.mode = .menu
        } else if preview == "peek" {
            nudger.show(Nudge(id: "study", kind: .study, title: String(localized: "Dags att plugga?"),
                              detail: String(localized: "En nivå i \("Termodynamik") räcker för i dag."),
                              action: .study(course: "")))
        } else if preview == "card" {
            model.card = NotchCard(courseKey: "", courseName: "Termodynamik", card: Flashcard(
                front: "Vad säger första huvudsatsen för ett slutet system?",
                back: "Ändringen i inre energi är tillfört värme minus utfört arbete:\n$$\\Delta U = Q - W$$",
                topic: "Första huvudsatsen", due: .now))
            model.mode = .card
        } else if let file = preview?.split(separator: ":", maxSplits: 1), file.count == 2, file[0] == "drop" {
            model.dropped([URL(filePath: String(file[1]))])
        } else if let file = preview?.split(separator: ":", maxSplits: 1), file.count == 2, file[0] == "ask",
                  let picture = FileManager.default.contents(atPath: String(file[1])) {
            model.show(picture: picture)
        } else if let file = preview?.split(separator: ":", maxSplits: 1), file[0] == "chat" {
            model.openChat()
            if file.count == 2 { Task { model.chat.add(await ChatPictures.read([URL(filePath: String(file[1]))])) } }
        } else if let preview, let picture = FileManager.default.contents(atPath: preview) {
            Task { await model.read(picture, forCourses: UserDefaults.standard.bool(forKey: "notchPreviewCourses")) }
        }
    }

    private func hide() {
        nudger.stop()
        model.music.stop()
        opening?.cancel()
        closing?.cancel()
        following?.cancel()
        following = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let screenWatch { NotificationCenter.default.removeObserver(screenWatch) }
        screenWatch = nil
        model.close()
        panel?.close()
        panel = nil
    }

    /// A MacBook's own screen that can be touched has a Dynamic Island in the middle of its top edge.
    private func hasIsland(_ screen: NSScreen) -> Bool {
        #if DEBUG
        // `-notchIsland YES` acts as if it had one, to see Snø's place there on another Mac.
        if UserDefaults.standard.bool(forKey: "notchIsland") { return true }
        #endif
        guard #available(macOS 27.0, *), screen.touchCapabilities.contains(.multiTouch),
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { return false }
        return CGDisplayIsBuiltin(number) != 0
    }

    /// The screen with the notch or the island, and otherwise the one with the menu bar.
    private func place() {
        guard let panel, let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 || hasIsland($0) })
                ?? NSScreen.screens.first
        else { return }
        let geometry = NotchGeometry(screen: screen.frame, topInset: screen.safeAreaInsets.top,
                                     leftArea: screen.auxiliaryTopLeftArea?.width,
                                     rightArea: screen.auxiliaryTopRightArea?.width,
                                     island: hasIsland(screen), menuBar: screen.frame.maxY - screen.visibleFrame.maxY)
        self.geometry = geometry
        let view = NotchView(geometry: geometry, model: model)
            .environment(state)
            .environment(study)
            .environment(\.mascotStyle, state.mascotStyle)
            .environment(\.locale, Swedish.locale)
            .environment(\.calendar, Swedish.calendar)
            .environment(\.timeZone, Swedish.timeZone)
        let host = FirstClickHost(rootView: view)
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
        // The window never moves or changes size while Snø is there. Only what is drawn in it does.
        let size = NotchView.canvas(geometry)
        panel.setFrame(geometry.frame(width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        modeChanged()
    }

    private func watch() {
        guard panel != nil else { return }
        withObservationTracking {
            _ = model.mode
            _ = model.ears
            _ = model.ask.started
            _ = model.chat.step
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.modeChanged()
                self?.watch()
            }
        }
    }

    /// While something is open the mouse is also asked for, since a window that is not active is not
    /// reliably told where it moves.
    private func modeChanged() {
        takeKeys()
        takeClicks()
        following?.cancel()
        following = nil
        guard model.mode != .closed else { return }
        following = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(80))
                self?.mouseMoved()
            }
        }
    }

    /// Where the black shape is now.
    private var shape: CGRect {
        guard let geometry else { return .zero }
        let size = model.size(geometry)
        return geometry.frame(width: size.width, height: size.height)
    }

    /// The keyboard is borrowed while there is something to write, without bringing Snø forward.
    private func takeKeys() {
        guard let panel else { return }
        let wants = model.mode == .typing || model.mode == .ask && model.ask.started
            || model.mode == .chat && model.chat.step != .choose
        guard wants != panel.takesKeys else { return }
        panel.takesKeys = wants
        if wants {
            panel.makeKey()
        } else if panel.isKeyWindow {
            // Taken off the screen for a moment, so that the keyboard goes back where it was.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }

    /// The window is larger than the shape, so it takes clicks only while the mouse is on the shape.
    /// Everywhere else they reach what is below.
    private func takeClicks() {
        panel?.ignoresMouseEvents = model.mode == .closed || !shape.insetBy(dx: 0, dy: -2).contains(NSEvent.mouseLocation)
    }

    private var carriesFile: Bool {
        let drag = NSPasteboard(name: .drag)
        return drag.changeCount != dragCount && drag.types?.contains(.fileURL) == true
    }

    private func mouseMoved() {
        guard panel != nil, let geometry else { return }
        takeClicks()
        guard !model.picking, !held else { return }
        let mouse = NSEvent.mouseLocation
        let pressed = NSEvent.pressedMouseButtons & 1 != 0
        if pressed, model.mode == .closed || model.mode == .menu, carriesFile,
           geometry.earsFrame.insetBy(dx: -40, dy: -30).contains(mouse) {
            opening?.cancel()
            opening = nil
            model.mode = .drop
        } else if model.mode == .drop, model.files.isEmpty {
            // Carried away again, or let go somewhere else.
            if pressed, shape.insetBy(dx: -40, dy: -30).contains(mouse) {
                closing?.cancel()
                closing = nil
            } else if closing == nil {
                closing = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled, let self else { return }
                    if self.model.mode == .drop, self.model.files.isEmpty { self.model.close() }
                    self.closing = nil
                }
            }
        } else if model.mode == .closed {
            let area = model.ears ? geometry.earsFrame : geometry.notch
            // The very top row of the screen is outside a rectangle that ends there.
            // Not while something else is being dragged past.
            guard !pressed, area.insetBy(dx: 0, dy: -2).contains(mouse) else {
                opening?.cancel()
                opening = nil
                return
            }
            guard opening == nil else { return }
            opening = Task { [weak self, delay = state.notchOpenDelay] in
                // With a delay, passing by does not open it.
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.model.mode = .menu
                self?.opening = nil
            }
        } else if model.mode == .menu {
            if shape.insetBy(dx: -24, dy: -24).contains(mouse) {
                closing?.cancel()
                closing = nil
            } else if closing == nil {
                closing = Task { [weak self, delay = state.notchClosingDelay] in
                    try? await Task.sleep(for: .seconds(delay))
                    guard !Task.isCancelled, let self else { return }
                    if self.model.mode == .menu { self.model.close() }
                    self.closing = nil
                }
            }
        }
    }
}
