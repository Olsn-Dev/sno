import SwiftUI

/// Snø thinking: snow falls while an answer is on its way. Still when motion is turned down.
struct ThinkingSnow: View {
    var text: LocalizedStringKey = "Snø tänker …"
    var showsMascot = true
    @Environment(\.motionDisabled) private var motionDisabled
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack(alignment: .leading) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: motionDisabled)) { context in
                let time = motionDisabled ? 0 : context.date.timeIntervalSinceReferenceDate
                Canvas { canvas, size in
                    for index in 0..<46 {
                        // Fixed numbers per flake, so that each keeps its own path.
                        let a = Double((index * 37) % 101) / 101, b = Double((index * 61) % 97) / 97
                        let radius = 1.2 + b * 2.2
                        let fall = (b * size.height + time * (10 + a * 22)).truncatingRemainder(dividingBy: size.height + 8) - 4
                        let x = a * size.width + sin(time * (0.6 + b) + a * 7) * 6
                        canvas.fill(Path(ellipseIn: CGRect(x: x, y: fall, width: radius * 2, height: radius * 2)),
                                    with: .color(theme.accentInk.opacity(0.25 + b * 0.5)))
                    }
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: 10) {
                if showsMascot { Mascot(pose: .thinking, size: 46) }
                Text(text).font(.app(12, .medium))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
        .clipped()
    }
}
