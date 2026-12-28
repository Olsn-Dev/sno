import SwiftUI

/// Six thin bars that sway from the middle while music plays, in the colours of its cover. They follow the
/// sound itself only when asked to, since that takes a permission.
struct NotchBars: View {
    let music: NotchMusic
    /// Used until the cover is known, or when there is none.
    let fallback: Color
    let still: Bool
    let follows: Bool
    @State private var listening = false

    private static let height: CGFloat = 16
    private static let width: CGFloat = 2.5
    private static let gap: CGFloat = 2
    private static let resting: [Float] = [0.2, 0.45, 0.7, 0.55, 0.35, 0.2]

    private var colors: [Color] {
        let tints = music.tints.map { Color(hue: $0.hue, saturation: $0.saturation, brightness: $0.brightness) }
        // Always two, so that the gradient can fade from one song's colours to the next.
        return [tints.first ?? fallback, tints.last ?? fallback]
    }

    var body: some View {
        let moving = music.playing && !still
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { context in
            let levels = !moving ? (still ? Self.resting : [Float](repeating: 0, count: NotchSpectrum.bars))
                : (follows ? music.sound.levels : nil) ?? Self.sway(at: context.date)
            HStack(spacing: Self.gap) {
                ForEach(0..<NotchSpectrum.bars, id: \.self) { bar in
                    Capsule().frame(width: Self.width,
                                    height: Self.width + (Self.height - Self.width) * CGFloat(levels[bar]))
                }
            }
        }
        // A frame of its own, so that the heights never move anything beside them.
        .frame(width: CGFloat(NotchSpectrum.bars) * (Self.width + Self.gap) - Self.gap, height: Self.height)
        .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
        .animation(.easeInOut(duration: 0.6), value: music.tints)
        .accessibilityHidden(true)
        .onAppear { listen(moving && follows) }
        .onChange(of: moving && follows) { _, on in listen(on) }
        .onDisappear { listen(false) }
    }

    private func listen(_ on: Bool) {
        guard on != listening else { return }
        listening = on
        if on { music.listen() } else { music.stopListening() }
    }

    /// A soft motion of its own. Each bar mixes two slow waves, so that the pattern does not soon repeat.
    static func sway(at date: Date) -> [Float] {
        let time = date.timeIntervalSinceReferenceDate
        return (0..<NotchSpectrum.bars).map { bar in
            let n = Double(bar)
            let wave = 0.65 * sin(time * (2.3 + 0.47 * n) + n * 1.9) + 0.35 * sin(time * (3.9 - 0.31 * n) + n * 0.7)
            // The middle bars reach higher than the outer ones.
            let reach = 0.55 + 0.25 * sin(.pi * (n + 0.5) / Double(NotchSpectrum.bars))
            return Float(0.12 + reach * (0.5 + 0.5 * wave))
        }
    }
}
