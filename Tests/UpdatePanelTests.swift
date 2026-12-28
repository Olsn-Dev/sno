import SwiftUI
import Testing
@testable import Sno

@MainActor struct UpdatePanelTests {
    /// The list of news only grows, and the update button must stay on the screen.
    @Test func thePanelFitsOnASmallScreen() {
        let release = Release(version: "v99.0.0", notes: String(repeating: "Nyhet\n", count: 40), asset: "Sno.zip")
        let view = NSHostingView(rootView: UpdatePanel(check: .latest(release)))
        #expect(view.fittingSize.height < 600)
    }
}
