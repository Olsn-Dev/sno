import SwiftUI

enum Accent: String, CaseIterable, Identifiable {
    case sunlitGold, warmHoney, softLemon, desertSand

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .sunlitGold: Color(hex: 0xF2D45C)
        case .warmHoney: Color(hex: 0xEDB54A)
        case .softLemon: Color(hex: 0xF4E583)
        case .desertSand: Color(hex: 0xD9B98A)
        }
    }

    var name: LocalizedStringKey {
        switch self {
        case .sunlitGold: "Solguld"
        case .warmHoney: "Varm honung"
        case .softLemon: "Mjuk citron"
        case .desertSand: "Ökensand"
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    static let ink = Color(hex: 0x222222)
    static let muted = Color(hex: 0x222222).opacity(0.55)
    static let nowLine = Color(hex: 0xD7263D)
}

extension Font {
    /// SF Rounded stands in for Outfit until the font is bundled.
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension EnvironmentValues {
    @Entry var accent: Color = Accent.sunlitGold.color
    @Entry var motionDisabled: Bool = false
}
