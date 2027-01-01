import SwiftUI

/// How large the text is, chosen in Settings beside the zoom, which enlarges everything.
enum TextSize: String, CaseIterable, Identifiable, Sendable {
    case normal, large, largest

    static let key = "textSize"
    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .normal: "Normal"
        case .large: "Större"
        case .largest: "Störst"
        }
    }

    var factor: Double {
        switch self {
        case .normal: 1
        case .large: 1.12
        case .largest: 1.25
        }
    }
}

/// Turns the sizes in the code into what is drawn where the text stands.
struct TextScale: Equatable, Sendable {
    enum Ground: Sendable {
        /// The main window, which is laid out on a larger canvas and drawn at 80 percent, see `AppState.scale`.
        /// Small text is enlarged there, or it would end up under the 10 points that are the least on a Mac.
        case canvas
        /// Sheets and popovers, which are drawn at full size.
        case window
        /// The notch, where the room is fixed.
        case fixed
    }

    var ground = Ground.fixed
    var size = TextSize.normal

    func points(_ size: CGFloat) -> CGFloat {
        let added: CGFloat = switch ground {
        // Three more up to 14, and less and less above it: a large title needs no help.
        case .canvas: max(0, 3 - max(0, size - 14) * 0.35)
        case .window: size < 14 ? 1 : 0
        case .fixed: 0
        }
        return ground == .fixed ? size : ((size + added) * self.size.factor * 2).rounded() / 2
    }

    /// For drawings and formulas, which grow as a whole.
    var drawing: CGFloat { points(13) / 13 }
}

extension EnvironmentValues {
    @Entry var textScale = TextScale()
}

/// A font of the app, whose size follows where it stands and what is chosen in Settings.
struct AppFont {
    let size: CGFloat
    var weight = Font.Weight.regular
    var design = Font.Design.rounded

    /// SF Rounded stands in for Outfit until the font is bundled.
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> AppFont { AppFont(size: size, weight: weight) }
    /// A symbol that stands beside text and grows with it.
    static func icon(_ size: CGFloat, _ weight: Font.Weight = .regular) -> AppFont {
        AppFont(size: size, weight: weight, design: .default)
    }
    static func code(_ size: CGFloat) -> AppFont { AppFont(size: size, design: .monospaced) }
}

private struct AppFontModifier: ViewModifier {
    let font: AppFont
    @Environment(\.textScale) private var scale

    func body(content: Content) -> some View {
        content.font(.system(size: scale.points(font.size), weight: font.weight, design: font.design))
    }
}

extension View {
    func font(_ font: AppFont) -> some View { modifier(AppFontModifier(font: font)) }

    /// For what is shown in a sheet or a popover, which is not drawn smaller like the window it came from.
    func inOwnWindow() -> some View {
        font(.app(13)).transformEnvironment(\.textScale) { if $0.ground == .canvas { $0.ground = .window } }
    }
}
