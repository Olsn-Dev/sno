import SwiftUI

/// The colours a calendar can have. Each one is tuned to the three themes.
enum CalendarColor: String, CaseIterable, Sendable {
    case snow, ice, aurora, lingon, sun, heather, midnight

    var name: String {
        switch self {
        case .snow: String(localized: "Standard")
        case .ice: String(localized: "Is")
        case .aurora: String(localized: "Norrsken")
        case .lingon: String(localized: "Lingon")
        case .sun: String(localized: "Sol")
        case .heather: String(localized: "Ljung")
        case .midnight: String(localized: "Midnatt")
        }
    }

    /// Nil for snow, which is the theme's own strong colour.
    private func hex(_ kind: Theme.Kind) -> UInt32? {
        let values: (nysno: UInt32, polarnatt: UInt32, stugan: UInt32)
        switch self {
        case .snow: return nil
        case .ice: values = (0x9CCBF2, 0x8FC9F5, 0xB4CCDE)
        case .aurora: values = (0x8ADBC2, 0x6FE3C1, 0xA9C6A4)
        case .lingon: values = (0xF0A39D, 0xF2968C, 0xB93D35)
        case .sun: values = (0xF5CD80, 0xF2C46B, 0xE5AE62)
        case .heather: values = (0xC4B3EC, 0xBFAAF2, 0xD0AFC4)
        case .midnight: values = (0x34517F, 0x4F6FAE, 0x2F4A5E)
        }
        return switch kind {
        case .nysno: values.nysno
        case .polarnatt: values.polarnatt
        case .stugan: values.stugan
        }
    }

    func fill(in theme: Theme) -> Color { hex(theme.kind).map { Color(hex: $0) } ?? theme.strong }

    func text(in theme: Theme) -> Color {
        switch self {
        case .snow: theme.onStrong
        case .midnight: .white
        case .lingon where theme.kind == .stugan: .white
        default: Color(hex: 0x16233F)
        }
    }

    struct Fill: ShapeStyle {
        let color: CalendarColor
        func resolve(in environment: EnvironmentValues) -> Color { color.fill(in: environment.theme) }
    }

    struct Text: ShapeStyle {
        let color: CalendarColor
        func resolve(in environment: EnvironmentValues) -> Color { color.text(in: environment.theme) }
    }
}
