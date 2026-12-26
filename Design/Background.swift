import SwiftUI

/// Procedurally drawn, blurred warm interior. Replaces a bundled photo, so nothing has to be downloaded.
struct RoomBackground: View {
    var aura: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xD2BC9C), Color(hex: 0x9C7B55), Color(hex: 0x55402D)],
                           startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
                          _ hex: UInt32, radius: CGFloat = 24) {
                    let frame = CGRect(x: x * size.width, y: y * size.height,
                                       width: w * size.width, height: h * size.height)
                    context.fill(Path(roundedRect: frame, cornerRadius: radius), with: .color(Color(hex: hex)))
                }
                rect(0.00, 0.00, 0.42, 0.62, 0xC4AE8D)          // wall
                rect(0.78, 0.14, 0.24, 0.55, 0xFFF3D0)          // window
                rect(0.86, 0.22, 0.12, 0.30, 0xC08F22, radius: 90) // autumn tree
                rect(0.91, 0.30, 0.09, 0.22, 0x4F5B22, radius: 90)
                rect(0.40, 0.34, 0.14, 0.20, 0x525C24, radius: 80) // plant
                rect(0.12, 0.54, 0.34, 0.24, 0xE9DCC6, radius: 60) // sofa
                rect(0.58, 0.56, 0.44, 0.28, 0xD6C4A6, radius: 60)
                rect(0.00, 0.80, 1.00, 0.20, 0x8E775A, radius: 0)  // rug
                rect(0.38, 0.70, 0.30, 0.07, 0x7A4A1E, radius: 40) // table
                rect(0.43, 0.76, 0.03, 0.18, 0x5E3814)
                rect(0.60, 0.76, 0.03, 0.18, 0x5E3814)
                rect(0.02, 0.82, 0.20, 0.20, 0xCDB690, radius: 100) // pouf
                rect(0.00, 0.08, 0.10, 0.05, 0x1F1710)             // shelf
            }
            .blur(radius: 16)
            if aura {
                RadialGradient(colors: [Color(hex: 0xF6CF6B).opacity(0.45), .clear],
                               center: .init(x: 0.68, y: 0.22), startRadius: 0, endRadius: 700)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
