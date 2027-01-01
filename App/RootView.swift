import SwiftUI

struct RootView: View {
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var study: StudyStore?
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var keyMonitor: Any?

    var body: some View {
        let theme = state.theme.theme(systemIsDark: colorScheme == .dark)
        ZStack {
            SnowBackground(theme: theme, glow: state.aura)
            GeometryReader { geo in
                // Lay out on a larger canvas and scale it down: the "viewport zoom" setting.
                let zoom = state.scale
                shell
                    .frame(width: geo.size.width / zoom, height: geo.size.height / zoom)
                    .scaleEffect(zoom, anchor: .topLeading)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
        }
        .environment(\.motionDisabled, state.reducedMotion || systemReduceMotion)
        .foregroundStyle(Paint.ink)
        .environment(\.theme, theme)
        // For text that has no size of its own, such as some fields. Inside the scale, so that it follows it.
        .font(.app(13))
        .environment(\.textScale, TextScale(ground: .canvas, size: state.textSize))
        .environment(\.mascotStyle, state.mascotStyle)
        .onChange(of: state.theme, initial: true) { NSApp.appearance = state.theme.appearance }
        .onAppear(perform: installKeyMonitor)
        .onAppear { state.showTutorialIfNew() }
        .onAppear { delegate.setOpenMain { openWindow(id: "main") } }
        .onChange(of: state.notchOn) { _, on in delegate.setNotch(on) }
        .task { await state.refreshCalendar() }
        .task { await state.checkForUpdate() }
        .onChange(of: state.reminders(study: study), initial: true) { _, reminders in
            guard state.remindersOn else { return }
            state.scheduleReminders(reminders)
        }
        .onChange(of: examsAhead, initial: true) { _, keys in study?.activeCourses = keys }
        .task(id: state.page) { await state.refreshMail() }
        .onChange(of: state.mailRead) { Task { await state.sortMail() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await state.refreshMail() }
            Task { await state.refreshTickTick() }
        }
        .onChange(of: study.map { Set($0.documents.map(\.courseKey)) }, initial: true) { _, keys in
            if let keys { state.setMaterialCourses(keys) }
        }
        // Not `.task(id:)`, which would cancel the fetch at the next change of page.
        .onChange(of: state.page, initial: true) { Task { await state.refreshTickTick() } }
        .task {
            // So that what is added in TickTick shows up while Snø is left open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(120))
                Task { await state.refreshTickTick() }
            }
        }
        .task {
            // So that new deadlines show up while Snø is left open.
            while !Task.isCancelled {
                await state.refreshFeed()
                try? await Task.sleep(for: .seconds(600))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await state.refreshCalendar() }
            Task { await state.refreshFeed() }
        }
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
    }

    private var examsAhead: [String] {
        guard let study else { return [] }
        return state.plannedCourses(study).filter { $0.exam.map { $0 > .now } == true }
            .sorted { ($0.exam!, $0.key) < ($1.exam!, $1.key) }.map(\.key)
    }

    private var shell: some View {
        VStack(spacing: 22) {
            TopBar()
            GeometryReader { viewport in
                ScrollView {
                    pageView
                        // The week view fills the window. In a very small window it scrolls instead.
                        .frame(height: state.page == .courses || state.page == .dashboard
                               || state.page == .calendar && state.calendarHeight == .fit
                               ? max(viewport.size.height - 6, state.page != .dashboard ? 540
                                     : viewport.size.width < DashboardView.narrow ? 1280 : 900) : nil, alignment: .top)
                        .padding(.bottom, 6)
                        .id(state.page)
                }
                .scrollIndicators(.never)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .padding(28)
        .shellGlass()
        .overlay { OverlayHost() }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 18)
    }

    @ViewBuilder private var pageView: some View {
        switch state.page {
        case .dashboard: DashboardView()
        case .courses: CoursesView()
        case .inbox: InboxView()
        case .calendar: CalendarPageView()
        case .tasks: TasksView()
        case .settings: SettingsView()
        case .notifications: NotificationsView()
        case .profile: ProfileView()
        }
    }

    /// N, 1–9 and Esc without modifiers; ignored while a text field has focus.
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let code = event.keyCode
            let characters = event.charactersIgnoringModifiers ?? ""
            let modified = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty
            let handled = MainActor.assumeIsolated {
                // Keys in the menus at the notch are not for this window.
                !(event.window is NotchPanel) && handleKey(code: code, characters: characters, modified: modified)
            }
            return handled ? nil : event
        }
    }

    private func handleKey(code: UInt16, characters: String, modified: Bool) -> Bool {
        if code == 53, state.overlay != nil {
            state.overlay = nil
            return true
        }
        if modified || state.overlay != nil || NSApp.keyWindow?.firstResponder is NSTextView { return false }
        if characters.lowercased() == "n" {
            state.overlay = .newTask
            return true
        }
        if let digit = Int(characters), (1...Page.allCases.count).contains(digit) {
            state.page = Page.allCases[digit - 1]
            return true
        }
        return false
    }
}
