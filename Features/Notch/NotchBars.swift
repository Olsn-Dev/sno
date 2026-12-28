import SwiftUI

/// Six thin bars that grow from the middle with the music, in the colours of its cover.
struct NotchBars: View {
    let music: NotchMusic
    /// Used until the cover is known, or when there is none.
    let fallback: Color
    let still: Bool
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
                : music.sound.levels ?? Self.idle(at: context.date)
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
        .onAppear { listen(moving) }
        .onChange(of: moving) { _, moving in listen(moving) }
        .onDisappear { listen(false) }
    }

    private func listen(_ on: Bool) {
        guard on != listening else { return }
        listening = on
        if on { music.listen() } else { music.stopListening() }
    }

    /// A low, slow swell for when the sound cannot be heard, so that it still reads as playing.
    private static func idle(at date: Date) -> [Float] {
        let time = date.timeIntervalSinceReferenceDate
        return (0..<NotchSpectrum.bars).map { Float(0.14 + 0.1 * sin(time * 2 - Double($0) * 0.8)) }
    }
}
