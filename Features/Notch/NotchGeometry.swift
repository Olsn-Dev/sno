import CoreGraphics

/// Where Snø sits on a screen. Plain numbers, so that it can be tested without a screen.
/// All rectangles are in AppKit's coordinates, with y going up.
struct NotchGeometry: Equatable {
    /// The hole in the screen, or the stand-in for one.
    let notch: CGRect
    let hasNotch: Bool
    private let screen: CGRect

    /// Room on each side of the notch for Snø and the time of the timer.
    static let ear: CGFloat = 58

    init(screen: CGRect, topInset: CGFloat, leftArea: CGFloat?, rightArea: CGFloat?) {
        self.screen = screen
        let measured = leftArea.flatMap { left in rightArea.map { screen.width - left - $0 } } ?? 0
        hasNotch = topInset > 0 && measured > 0 && measured < screen.width
        // Without a notch there is only a narrow strip at the middle of the top edge to aim for.
        let size = hasNotch ? CGSize(width: measured, height: topInset) : CGSize(width: 180, height: 6)
        notch = CGRect(x: screen.midX - size.width / 2, y: screen.maxY - size.height, width: size.width, height: size.height)
    }

    /// The black shape, hanging from the top of the screen.
    func frame(width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: screen.midX - width / 2, y: screen.maxY - height, width: width, height: height)
    }

    /// The room taken at the top before content can start.
    var top: CGFloat { hasNotch ? notch.height : 0 }
    var earsFrame: CGRect { frame(width: notch.width + Self.ear * 2, height: max(notch.height, 32)) }
}
