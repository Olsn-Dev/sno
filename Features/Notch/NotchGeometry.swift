import CoreGraphics

/// Where Snø sits on a screen. Plain numbers, so that it can be tested without a screen.
/// All rectangles are in AppKit's coordinates, with y going up.
struct NotchGeometry: Equatable {
    /// The hole in the screen, or the stand-in for one.
    let notch: CGRect
    let hasNotch: Bool
    private let screen: CGRect
    private let topInset: CGFloat
    /// How far below the top edge Snø hangs. Zero but on a screen with a Dynamic Island.
    private let drop: CGFloat

    /// Room on each side of the notch for Snø and the time of the timer.
    static let ear: CGFloat = 58

    /// With `island` the top of the screen belongs to the Dynamic Island, and Snø hangs below the menu bar
    /// instead. The island's size is not known, so the drop is never less than the tallest notch there is.
    init(screen: CGRect, topInset: CGFloat, leftArea: CGFloat?, rightArea: CGFloat?, island: Bool = false,
         menuBar: CGFloat = 0) {
        self.screen = screen
        self.topInset = topInset
        let measured = leftArea.flatMap { left in rightArea.map { screen.width - left - $0 } } ?? 0
        hasNotch = !island && topInset > 0 && measured > 0 && measured < screen.width
        drop = island ? max(menuBar, topInset, 38) : 0
        // Without a notch there is only a narrow strip at the middle of the top edge to aim for.
        // Under the menu bar there is no screen edge to stop the mouse, so the strip is a little taller there.
        let size = hasNotch ? CGSize(width: measured, height: topInset) : CGSize(width: 180, height: island ? 12 : 6)
        notch = CGRect(x: screen.midX - size.width / 2, y: screen.maxY - drop - size.height,
                       width: size.width, height: size.height)
    }

    /// The black shape, hanging from the top of the screen.
    func frame(width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: screen.midX - width / 2, y: screen.maxY - drop - height, width: width, height: height)
    }

    /// The room taken at the top before content can start.
    /// What macOS keeps free counts even when it does not say how wide the hole is, so that nothing ends up
    /// behind a camera that is not shaped as today's notch.
    var top: CGFloat { drop > 0 ? 0 : max(topInset, hasNotch ? notch.height : 0) }
    var earsFrame: CGRect { frame(width: notch.width + Self.ear * 2, height: max(notch.height, 32)) }
}
