import SwiftUI
import UserNotifications

@main
struct SnoApp: App {
    @State private var state: AppState
    @State private var study: StudyStore?
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        // A chosen backup is put in place before anything opens the data. Not under tests.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            Backup(folder: AppIdentity.folder).applyPendingRestore(defaults: .standard)
            // Before the first translated text is read.
            AppLanguage.keepSwedishForEarlierUsers()
            UNUserNotificationCenter.current().delegate = ReminderPresenter.shared
        }
        let state = AppState(), study = StudyStore.live()
        _state = State(initialValue: state)
        _study = State(initialValue: study)
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            delegate.start(state: state, study: study)
        }
    }

    var body: some Scene {
        Window("Snø", id: "main") {
            RootView(delegate: delegate)
                .environment(state)
                .environment(study)
                .environment(\.locale, Swedish.locale)
                .environment(\.calendar, Swedish.calendar)
                .environment(\.timeZone, Swedish.timeZone)
                .frame(minWidth: 1100, minHeight: 720)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 940)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Inställningar …") { state.page = .settings }.keyboardShortcut(",")
            }
            CommandGroup(replacing: .newItem) {
                Button("Ny uppgift") { state.overlay = .newTask }.keyboardShortcut("n")
                Button("Ny kurs") { state.overlay = .newCourse }.keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandGroup(after: .textEditing) {
                Button("Sök") { state.overlay = .search }.keyboardShortcut("f")
                // Kept for those who learnt it.
                Button("Snabbsök") { state.overlay = .search }.keyboardShortcut("k")
            }
            CommandGroup(after: .toolbar) {
                Button("Fråga Snø") { state.overlay = .clade }.keyboardShortcut("j")
                Divider()
                Button("Zooma in") { state.stepZoom(1) }.keyboardShortcut("+")
                Button("Zooma ut") { state.stepZoom(-1) }.keyboardShortcut("-")
                Button("Normal storlek") { state.zoom = 1 }.keyboardShortcut("0")
            }
            CommandMenu("Gå till") {
                ForEach(Array(Page.tabs.enumerated()), id: \.element) { index, page in
                    Button(page.title) { state.page = page }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
        }
    }
}
