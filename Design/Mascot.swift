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

/// The Snø cloud. Template images, so it takes the colour it is given.
struct Mascot: View {
    var pose: MascotPose = .logo
    var size: CGFloat
    var paint: Paint = .ink

    var body: some View {
        Image(pose.rawValue)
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
