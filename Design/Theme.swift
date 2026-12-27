import SwiftUI

/// What the user picks in Settings.
enum ThemeChoice: String, CaseIterable, Identifiable {
    case automatic, nysno, polarnatt, stugan

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .automatic: "Automatiskt"
        case .nysno: "Nysnö"
        case .polarnatt: "Polarnatt"
        case .stugan: "Stugan"
        }
    }

    /// Automatic follows the macOS appearance.
    func theme(systemIsDark: Bool) -> Theme {
        switch self {
        case .automatic: systemIsDark ? .polarnatt : .nysno
        case .nysno: .nysno
        case .polarnatt: .polarnatt
        case .stugan: .stugan
        }
    }

    /// Nil lets the app follow the system.
    var appearance: NSAppearance? {
        switch self {
        case .automatic: nil
        case .polarnatt: NSAppearance(named: .darkAqua)
        case .nysno, .stugan: NSAppearance(named: .aqua)
        }
    }
}

struct Theme: Equatable, Sendable {
    enum Kind: Sendable { case nysno, polarnatt, stugan }

    let kind: Kind
    let ink, muted, strong, onStrong: Color
    let accent, onAccent, accentOnStrong, accentInk: Color
    /// Cards and capsules on the window.
    let surface: Color
    /// Rows and tracks inside a card.
    let inset: Color
    let line, panel, warning, glassTint: Color
    /// White at full strength would be far too bright on a dark background.
    let surfaceScale: Double
    /// The drawing of the level that is next.
    let art: Color
    let clear = Color.clear

    var isDark: Bool { kind == .polarnatt }

    static let nysno = Theme(
        kind: .nysno, ink: Color(hex: 0x16233F), muted: Color(hex: 0x16233F).opacity(0.66),
        strong: Color(hex: 0x16233F), onStrong: .white,
        accent: Color(hex: 0x8CC4F0), onAccent: Color(hex: 0x16233F),
        accentOnStrong: Color(hex: 0x8CC4F0), accentInk: Color(hex: 0x2A6FAE),
        surface: .white, inset: Color(hex: 0xDCE7F5).opacity(0.75),
        line: Color(hex: 0x16233F).opacity(0.15), panel: Color(hex: 0xF4F8FD),
        warning: Color(hex: 0x8A5200), glassTint: Color(hex: 0xBFD6F0).opacity(0.35), surfaceScale: 1,
        art: Color(hex: 0x2A6FAE))

    static let polarnatt = Theme(
        kind: .polarnatt, ink: Color(hex: 0xF0F6FF), muted: Color(hex: 0xF0F6FF).opacity(0.66),
        strong: Color(hex: 0xF0F6FF), onStrong: Color(hex: 0x16233F),
        accent: Color(hex: 0x6FE3C1), onAccent: Color(hex: 0x0B1226),
        accentOnStrong: Color(hex: 0x0F7560), accentInk: Color(hex: 0x6FE3C1),
        surface: .white, inset: .white.opacity(0.09),
        line: .white.opacity(0.12), panel: Color(hex: 0x1B2848),
        warning: Color(hex: 0xF2C46B), glassTint: Color(hex: 0x16233F).opacity(0.3), surfaceScale: 0.12,
        art: Color(hex: 0x6C9BE8))

    static let stugan = Theme(
        kind: .stugan, ink: Color(hex: 0x16233F), muted: Color(hex: 0x16233F).opacity(0.66),
        strong: Color(hex: 0x16233F), onStrong: Color(hex: 0xFFFDF8),
        accent: Color(hex: 0xB93D35), onAccent: Color(hex: 0xFFFDF8),
        accentOnStrong: Color(hex: 0xF2968C), accentInk: Color(hex: 0xA8342D),
        surface: Color(hex: 0xFFFDF8), inset: Color(hex: 0xECE3D2).opacity(0.7),
        line: Color(hex: 0x16233F).opacity(0.12), panel: Color(hex: 0xFBF7EE),
        warning: Color(hex: 0x8A5200), glassTint: Color(hex: 0xFFFDF8).opacity(0.3), surfaceScale: 1,
        art: Color(hex: 0x2F5D50))
}

/// A colour role that is looked up in the current theme when it is drawn.
struct Paint: ShapeStyle, Equatable {
    let role: KeyPath<Theme, Color> & Sendable
    var alpha: Double = 1

    func resolve(in environment: EnvironmentValues) -> Color {
        let theme = environment.theme
        let scale = role == \Theme.surface ? theme.surfaceScale : 1
        return theme[keyPath: role].opacity(alpha * scale)
    }

    func opacity(_ value: Double) -> Paint { Paint(role: role, alpha: alpha * value) }

    static let ink = Paint(role: \.ink)
    static let art = Paint(role: \.art)
    static let muted = Paint(role: \.muted)
    static let strong = Paint(role: \.strong)
    static let onStrong = Paint(role: \.onStrong)
    static let accent = Paint(role: \.accent)
    static let onAccent = Paint(role: \.onAccent)
    static let accentOnStrong = Paint(role: \.accentOnStrong)
    static let accentInk = Paint(role: \.accentInk)
    static let surface = Paint(role: \.surface)
    static let inset = Paint(role: \.inset)
    static let line = Paint(role: \.line)
    static let panel = Paint(role: \.panel)
    static let warning = Paint(role: \.warning)
    static let clear = Paint(role: \.clear)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    static let nowLine = Color(hex: 0xD7263D)
}

extension Font {
    /// SF Rounded stands in for Outfit until the font is bundled.
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension EnvironmentValues {
    @Entry var theme: Theme = .nysno
    @Entry var motionDisabled: Bool = false
}
