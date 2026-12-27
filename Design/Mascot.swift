import SwiftUI

enum MascotPose: String, CaseIterable {
    /// The pose from the logo.
    case logo = "Mascot"
    case calm = "mascot-calm", waving = "mascot-waving", thinking = "mascot-thinking"
    case determined = "mascot-determined", cheering = "mascot-cheering", worried = "mascot-worried"
    case walking = "mascot-walking", welcoming = "mascot-welcoming", reading = "mascot-reading"
    case running = "mascot-running", surprised = "mascot-surprised", sleeping = "mascot-sleeping"

    /// Snø is asleep from 22 to 06.
    static func greeting(hour: Int) -> MascotPose {
        hour >= 22 || hour < 6 ? .sleeping : .waving
    }
}

/// How Snø is dressed. The choice holds everywhere in the app.
enum MascotStyle: String, CaseIterable, Identifiable {
    case viking, girl, king, wizard, professor

    var id: Self { self }

    var name: String {
        switch self {
        case .viking: String(localized: "Viking")
        case .girl: String(localized: "Rosett")
        case .king: String(localized: "Kung")
        case .wizard: String(localized: "Trollkarl")
        case .professor: String(localized: "Professorn")
        }
    }

    /// The rank that unlocks the style. All the others are there from the start.
    var unlock: Rank? { self == .professor ? .igloo : nil }

    func isOpen(days: Int) -> Bool { unlock.map { Rank.of(days).rawValue >= $0.rawValue } ?? true }

    func image(_ pose: MascotPose) -> String {
        guard self != .viking else { return pose.rawValue }
        // The other styles have no drawing of the logo's own, which is the calm pose.
        let pose = pose == .logo ? .calm : pose
        return pose.rawValue.replacingOccurrences(of: "mascot-", with: "\(rawValue)-")
    }
}

extension EnvironmentValues {
    @Entry var mascotStyle: MascotStyle = .viking
}

/// The Snø cloud. Template images, so it takes the colour it is given.
struct Mascot: View {
    var pose: MascotPose = .logo
    var size: CGFloat
    var paint: Paint = .ink
    @Environment(\.mascotStyle) private var style

    var body: some View {
        Image(style.image(pose))
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(paint)
            .accessibilityHidden(true)
    }
}

struct MascotEmpty: View {
    let pose: MascotPose
    let text: LocalizedStringKey
    var size: CGFloat = 72
    var paint: Paint = .ink

    var body: some View {
        VStack(spacing: 8) {
            Mascot(pose: pose, size: size, paint: paint)
            Text(text).font(.app(13, .medium)).multilineTextAlignment(.center).opacity(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }
}
