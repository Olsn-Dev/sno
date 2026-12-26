import SwiftUI

/// The one native Liquid Glass surface. Everything inside it uses plain translucent fills,
/// because glass cannot sample other glass and nested glass turns muddy.
struct ShellGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var radius: CGFloat = 40

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if reduceTransparency {
                    shape.fill(.ultraThinMaterial)
                } else {
                    Color.clear.glassEffect(.clear.tint(Color(hex: 0xE9D3AC).opacity(0.12)), in: shape)
                }
            }
            .overlay { shape.strokeBorder(.white.opacity(0.75), lineWidth: 1.2).allowsHitTesting(false) }
    }
}

/// Frosted card on top of the shell.
struct Frost: ViewModifier {
    var radius: CGFloat = 28
    var opacity: Double = 0.24

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(.white.opacity(opacity), in: shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0.25)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

/// Staggered card entrance.
struct Entrance: ViewModifier {
    @Environment(\.motionDisabled) private var motionDisabled
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || motionDisabled ? 1 : 0)
            .offset(y: shown || motionDisabled ? 0 : 18)
            .onAppear {
                withAnimation(.spring(duration: 0.55).delay(Double(index) * 0.06)) { shown = true }
            }
    }
}

extension View {
    func shellGlass(radius: CGFloat = 40) -> some View { modifier(ShellGlass(radius: radius)) }
    func frost(radius: CGFloat = 28, opacity: Double = 0.24) -> some View {
        modifier(Frost(radius: radius, opacity: opacity))
    }
    func entrance(_ index: Int) -> some View { modifier(Entrance(index: index)) }
}
