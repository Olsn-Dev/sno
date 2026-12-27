import SwiftUI

/// Snø thinking, under the sky of the student's rank, while an answer is on its way. Still when motion is turned down.
struct ThinkingSnow: View {
    var text: LocalizedStringKey = "Snø tänker …"
    var showsMascot = true
    @Environment(StudyStore.self) private var store: StudyStore?
    @Environment(\.motionDisabled) private var motionDisabled

    var body: some View {
        let rank = Rank.of(store?.goalDays ?? 0)
        HStack(spacing: 12) {
            // Snø, or the rank's own figure where the mascot already stands beside.
            ZStack {
                Circle().fill(Color(white: 0.96))
                if showsMascot {
                    Mascot(pose: .thinking, size: 36).environment(\.theme, .nysno)
                } else {
                    RankFigure(rank: rank).padding(7)
                }
                Circle().strokeBorder(rank.tint, lineWidth: 2)
            }
            .frame(width: showsMascot ? 46 : 34, height: showsMascot ? 46 : 34)
            Text(text).font(.app(12, .medium))
            dots(rank)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 3)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 70, alignment: .leading)
        // The sky has no edge: it fades out into whatever lies behind.
        .background {
            RankSky(rank: rank)
                .mask { RoundedRectangle(cornerRadius: 30, style: .continuous).padding(9).blur(radius: 9) }
        }
    }

    /// Three dots that light up one after the other.
    private func dots(_ rank: Rank) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: motionDisabled)) { context in
            let time = motionDisabled ? 0 : context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { index in
                    let glow = (sin(time * 2.6 - Double(index) * 0.9) + 1) / 2
                    Circle().fill(rank.tint).frame(width: 5, height: 5)
                        .opacity(0.3 + glow * 0.7)
                        .offset(y: -2 * glow)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
