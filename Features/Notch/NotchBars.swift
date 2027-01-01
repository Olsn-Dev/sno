import SwiftUI

/// Six thin bars that beat from the middle while music plays, in the colours of its cover. They follow the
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

    /// How long a beat of the made-up song lasts: 96 to the minute, and so calm.
    private static let beat = 0.625
    /// For each bar, how hard it is struck on the eight half beats of a bar of music. From the left: the drum,
    /// the bass, the backbeat, the tune and two cymbals.
    private static let pattern: [[Double]] = [
        [0.95, 0, 0.15, 0, 0.75, 0.35, 0.15, 0],
        [0.80, 0, 0.35, 0.55, 0.65, 0, 0.40, 0.45],
        [0.25, 0.15, 0.90, 0.20, 0.30, 0.15, 0.85, 0.30],
        [0.55, 0.45, 0.50, 0.70, 0.40, 0.65, 0.55, 0.60],
        [0.30, 0.60, 0.25, 0.65, 0.30, 0.60, 0.25, 0.70],
        [0.20, 0.40, 0.15, 0.45, 0.20, 0.40, 0.15, 0.55],
    ]
    /// How long each bar takes to fall back. Low notes ring longer than high ones.
    private static let fall = [0.30, 0.38, 0.26, 0.34, 0.20, 0.17]

    /// A motion of its own that behaves like music: every bar is struck in time, quick up and slower down, and
    /// no two rounds are quite alike.
    static func sway(at date: Date) -> [Float] {
        let time = date.timeIntervalSinceReferenceDate
        let half = beat / 2
        let now = Int((time / half).rounded(.down))
        // The song swells and sinks over a few bars of music.
        let swell = 0.85 + 0.15 * sin(time * 2 * .pi / (beat * 16))
        return (0..<NotchSpectrum.bars).map { bar in
            var level = 0.0
            // Earlier strikes are still ringing.
            for step in (now - 5)...now {
                let since = time - Double(step) * half
                let rise = min(since / 0.09, 1)
                let envelope = rise * rise * (3 - 2 * rise) * exp(-max(since - 0.09, 0) / fall[bar])
                let strength = pattern[bar][((step % 8) + 8) % 8] * (0.65 + 0.35 * chance(step, bar))
                level = max(level, strength * envelope)
            }
            return Float(0.1 + 0.82 * level * swell)
        }
    }

    /// A number from 0 to 1 that is always the same for the same strike.
    private static func chance(_ step: Int, _ bar: Int) -> Double {
        var x = UInt64(bitPattern: Int64(step &* 31 &+ bar))
        x = (x ^ (x >> 30)) &* 0xbf58476d1ce4e5b9
        x = (x ^ (x >> 27)) &* 0x94d049bb133111eb
        return Double((x ^ (x >> 31)) % 1000) / 999
    }
}
