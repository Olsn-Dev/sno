import SwiftUI

/// The black shape that flows out of the notch: hollow curves where it meets the top of the screen, and
/// round corners below. All its measures can be animated, so that it pours out rather than jumps.
struct NotchShape: Shape {
    var width: CGFloat
    var height: CGFloat
    /// The hollow curve at each top corner.
    var flare: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(.init(width, height), .init(flare, radius)) }
        set {
            (width, height) = (newValue.first.first, newValue.first.second)
            (flare, radius) = (newValue.second.first, newValue.second.second)
        }
    }

    func path(in rect: CGRect) -> Path {
        let left = rect.midX - width / 2, right = rect.midX + width / 2
        let top = rect.minY, bottom = rect.minY + max(0, height)
        let r = max(0, min(radius, height / 2, width / 2))
        let f = max(0, min(flare, height - r))
        // How far along its tangent a curve is pulled, to be round without a flat part.
        let pull: CGFloat = 0.55
        var path = Path()
        path.move(to: CGPoint(x: left - f, y: top))
        path.addCurve(to: CGPoint(x: left, y: top + f),
                      control1: CGPoint(x: left - f * (1 - pull), y: top), control2: CGPoint(x: left, y: top + f * (1 - pull)))
        path.addLine(to: CGPoint(x: left, y: bottom - r))
        path.addCurve(to: CGPoint(x: left + r, y: bottom),
                      control1: CGPoint(x: left, y: bottom - r * (1 - pull)), control2: CGPoint(x: left + r * (1 - pull), y: bottom))
        path.addLine(to: CGPoint(x: right - r, y: bottom))
        path.addCurve(to: CGPoint(x: right, y: bottom - r),
                      control1: CGPoint(x: right - r * (1 - pull), y: bottom), control2: CGPoint(x: right, y: bottom - r * (1 - pull)))
        path.addLine(to: CGPoint(x: right, y: top + f))
        path.addCurve(to: CGPoint(x: right + f, y: top),
                      control1: CGPoint(x: right, y: top + f * (1 - pull)), control2: CGPoint(x: right + f * (1 - pull), y: top))
        path.closeSubpath()
        return path
    }
}
