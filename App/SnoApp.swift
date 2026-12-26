import SwiftUI

@main
struct SnoApp: App {
    @State private var state = AppState()

    var body: some Scene {
        Window("Snø", id: "main") {
            RootView()
                .environment(state)
                .environment(\.locale, Swedish.locale)
                .environment(\.calendar, Swedish.calendar)
                .environment(\.timeZone, Swedish.timeZone)
                .preferredColorScheme(.light)
                .frame(minWidth: 1100, minHeight: 720)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 940)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Sök") { state.overlay = .search }.keyboardShortcut("k")
            }
        }
    }
}
