import SwiftUI

/// The rank by the dashboard's greeting: a calm, moving badge that grows into the road through all ranks.
struct RankCard: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?
    @Environment(\.motionDisabled) private var motionDisabled
    /// The highest rank already shown, so that a new one is celebrated once.
    @AppStorage("seenRank") private var seen = 0
    @State private var open = false
    @State private var party = false

    private static let closed = CGSize(width: 262, height: 64)
    private static let opened = CGSize(width: 440, height: 218)

    var body: some View {
        if let store, !state.courses.isEmpty {
            let days = store.goalDays
            let rank = Rank.of(days)
            let streak = store.streak(state.courses.map(\.id))
            // The card keeps its small place in the header and grows over what is below.
            Color.clear
                .frame(width: Self.closed.width, height: Self.closed.height)
                .overlay(alignment: .topLeading) { card(rank, days: days, streak: streak) }
                .onAppear {
                    guard rank.rawValue > seen else { return }
                    seen = rank.rawValue
                    party = true
                    withAnimation(spring) { open = true }
                }
        }
    }

    private var spring: Animation? { motionDisabled ? nil : .spring(response: 0.45, dampingFraction: 0.82) }

    private func card(_ rank: Rank, days: Int, streak: Int) -> some View {
        let size = open ? Self.opened : Self.closed
        let shape = RoundedRectangle(cornerRadius: open ? 30 : Self.closed.height / 2)
        return Button {
            withAnimation(spring) { open.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    medal(rank, days: days)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Din rang").font(.app(11)).opacity(0.8)
                        Text(verbatim: rank.name).font(.app(18, .medium))
                    }
                    Spacer(minLength: 4)
                    if streak > 0 {
                        Image(systemName: "flame.fill").foregroundStyle(Color(red: 1, green: 0.64, blue: 0.3))
                        Text(streak, format: .number).font(.app(17, .medium))
                    }
                }
                .padding(.leading, 6)
                .padding(.trailing, 20)
                .frame(height: Self.closed.height)
                if open {
                    road(rank, days: days, streak: streak)
                        .transition(.opacity.combined(with: .offset(y: -8)))
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 3)
            .frame(width: size.width, height: size.height, alignment: .top)
            .background { RankSky(rank: rank) }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.18)))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .shadow(color: .black.opacity(open ? 0.3 : 0), radius: 18, y: 8)
        .overlay {
            if party { Celebration().frame(width: Self.opened.width, height: Self.opened.height).clipShape(shape) }
        }
        .accessibilityLabel(Text("Din rang: \(rank.name)"))
        .accessibilityHint(Text("Visa alla ranger"))
    }

    private func medal(_ rank: Rank, days: Int) -> some View {
        let share = rank.next.map { Double(days - rank.days) / Double($0.days - rank.days) } ?? 1
        return ZStack {
            Circle().fill(Color(white: 0.96))
            RankFigure(rank: rank).padding(11)
            Circle().stroke(rank.tint.opacity(0.3), lineWidth: 4).padding(-2)
            Circle().trim(from: 0, to: max(0.03, share))
                .stroke(rank.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(-2)
        }
        .frame(width: 48, height: 48)
        .padding(2)
    }

    /// All five ranks in a row, and what is left to the next one.
    private func road(_ rank: Rank, days: Int, streak: Int) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Rank.allCases, id: \.self) { step in
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().fill(step.rawValue <= rank.rawValue ? Color(white: 0.96) : .white.opacity(0.16))
                            RankFigure(rank: step).padding(step == rank ? 7 : 6)
                                .opacity(step.rawValue <= rank.rawValue ? 1 : 0.45)
                            if step == rank { Circle().strokeBorder(step.tint, lineWidth: 3) }
                        }
                        .frame(width: step == rank ? 40 : 30, height: step == rank ? 40 : 30)
                        .frame(height: 42)
                        Text(verbatim: step.name).font(.app(11, step == rank ? .semibold : .regular))
                        Text("\(step.days) dagar").font(.app(10)).opacity(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Group {
                if let next = rank.next {
                    Text("Dagar kvar till \(next.name): \(next.days - days)")
                } else {
                    Text("Du har nått den högsta rangen.")
                }
            }
            .font(.app(12, .medium))
            Text("Svit: \(streak) pluggdagar i rad. En dag räknas när du har klarat en nivå.")
                .font(.app(10)).opacity(0.75)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }
}

extension Rank {
    var tint: Color {
        switch self {
        case .flake: Color(red: 0.56, green: 0.82, blue: 1)
        case .ball: Color(red: 0.5, green: 0.88, blue: 0.76)
        case .snowman: Color(red: 0.72, green: 0.65, blue: 1)
        case .igloo: Color(red: 0.4, green: 0.91, blue: 1)
        case .summit: Color(red: 1, green: 0.83, blue: 0.42)
        }
    }

    /// The two ends of the badge's sky.
    var sky: [Color] {
        let hex: [[UInt32]] = [[0x3D4A74, 0x53639A], [0x365173, 0x3F7D86], [0x463F78, 0x6A5AA8],
                               [0x173A5C, 0x1F5F72], [0x2A1F55, 0x5A3A6E]]
        return hex[rawValue].map {
            Color(red: Double($0 >> 16 & 0xFF) / 255, green: Double($0 >> 8 & 0xFF) / 255, blue: Double($0 & 0xFF) / 255)
        }
    }
}

/// Each rank's own little drawing, in a square.
struct RankFigure: View {
    let rank: Rank

    var body: some View {
        Canvas { canvas, size in
            let s = min(size.width, size.height)
            let ink = Color(red: 0.11, green: 0.15, blue: 0.28)
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
                Path(ellipseIn: CGRect(x: (x - r) * s, y: (y - r) * s, width: 2 * r * s, height: 2 * r * s))
            }
            func shape(_ points: [CGPoint]) -> Path {
                Path { path in
                    path.addLines(points)
                    path.closeSubpath()
                }
            }
            let line = StrokeStyle(lineWidth: max(1.2, s * 0.07), lineCap: .round)
            switch rank {
            case .flake:
                var arms = Path()
                for i in 0..<6 {
                    let angle = Double(i) * .pi / 3
                    func out(_ from: CGPoint, _ a: Double, _ length: Double) -> CGPoint {
                        CGPoint(x: from.x + cos(a) * length * s, y: from.y + sin(a) * length * s)
                    }
                    let centre = p(0.5, 0.5), fork = out(centre, angle, 0.29)
                    arms.move(to: centre)
                    arms.addLine(to: out(centre, angle, 0.48))
                    for side in [-0.75, 0.75] {
                        arms.move(to: fork)
                        arms.addLine(to: out(fork, angle + side, 0.16))
                    }
                }
                canvas.stroke(arms, with: .color(ink), style: line)
            case .ball:
                canvas.fill(circle(0.5, 0.5, 0.44), with: .color(Color(red: 0.81, green: 0.89, blue: 1)))
                canvas.stroke(circle(0.5, 0.5, 0.44), with: .color(ink), style: line)
                for (x, y) in [(0.36, 0.38), (0.66, 0.52), (0.44, 0.7)] { canvas.fill(circle(x, y, 0.055), with: .color(ink)) }
            case .snowman:
                canvas.stroke(circle(0.5, 0.74, 0.25), with: .color(ink), style: line)
                canvas.stroke(circle(0.5, 0.36, 0.18), with: .color(ink), style: line)
                canvas.fill(Path(CGRect(x: 0.3 * s, y: 0.15 * s, width: 0.4 * s, height: 0.07 * s)), with: .color(ink))
                canvas.fill(Path(CGRect(x: 0.38 * s, y: 0, width: 0.24 * s, height: 0.18 * s)), with: .color(ink))
                canvas.fill(circle(0.43, 0.33, 0.035), with: .color(ink))
                canvas.fill(circle(0.57, 0.33, 0.035), with: .color(ink))
                canvas.fill(shape([p(0.5, 0.39), p(0.74, 0.43), p(0.5, 0.45)]), with: .color(.orange))
                canvas.fill(circle(0.5, 0.67, 0.035), with: .color(ink))
                canvas.fill(circle(0.5, 0.81, 0.035), with: .color(ink))
            case .igloo:
                var dome = Path()
                dome.addArc(center: p(0.5, 0.82), radius: 0.48 * s, startAngle: .degrees(180), endAngle: .degrees(0),
                            clockwise: false)
                canvas.fill(dome, with: .color(ink))
                var joints = Path()
                for y in [0.62, 0.48] {
                    joints.move(to: p(0.14, y))
                    joints.addLine(to: p(0.86, y))
                }
                canvas.stroke(joints, with: .color(.white), lineWidth: max(1, s * 0.035))
                var door = Path()
                door.addArc(center: p(0.5, 0.82), radius: 0.17 * s, startAngle: .degrees(180), endAngle: .degrees(0),
                            clockwise: false)
                canvas.fill(door, with: .color(.orange))
            case .summit:
                canvas.fill(shape([p(0, 0.92), p(0.45, 0.24), p(1, 0.92)]), with: .color(ink))
                canvas.fill(shape([p(0.31, 0.45), p(0.45, 0.24), p(0.62, 0.45), p(0.52, 0.41), p(0.44, 0.5)]),
                            with: .color(.white))
                var pole = Path()
                pole.move(to: p(0.45, 0.24))
                pole.addLine(to: p(0.45, 0.02))
                canvas.stroke(pole, with: .color(ink), style: line)
                canvas.fill(shape([p(0.47, 0.02), p(0.76, 0.09), p(0.47, 0.17)]), with: .color(.red))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The badge's background. It moves slowly, and stands still when motion is turned down or the window is not the
/// active one: every frame lays out the whole window again.
struct RankSky: View {
    let rank: Rank
    @Environment(\.motionDisabled) private var motionDisabled
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: motionDisabled || !appearsActive)) { context in
            let time = motionDisabled ? 3 : context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 3600)
            Canvas { canvas, size in draw(&canvas, size, time) }
        }
        .accessibilityHidden(true)
    }

    /// Fixed numbers per flake or star, so that each keeps its own path.
    private func seed(_ index: Int, _ kind: Int) -> Double {
        let value = sin(Double(index) * 91.7 + Double(kind) * 47.3) * 43758.5
        return value - value.rounded(.down)
    }

    private func draw(_ canvas: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        func dot(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
            canvas.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(color))
        }
        canvas.fill(Path(CGRect(origin: .zero, size: size)),
                    with: .linearGradient(Gradient(colors: rank.sky), startPoint: .zero,
                                          endPoint: CGPoint(x: w, y: h)))
        if rank.rawValue >= Rank.igloo.rawValue {
            // Northern lights: three slow bands.
            let colors = [Color(red: 0.36, green: 1, blue: 0.77), Color(red: 0.47, green: 0.59, blue: 1),
                          Color(red: 0.78, green: 0.51, blue: 1)]
            for (band, color) in colors.enumerated() {
                for x in stride(from: 0.0, to: w, by: 5) {
                    let y = 8 + Double(band) * 14 + sin(x / 60 + t * 0.25 + Double(band) * 2) * 10
                    canvas.fill(Path(CGRect(x: x, y: y - 10, width: 5, height: 50)),
                                with: .linearGradient(Gradient(colors: [color.opacity(0), color.opacity(0.15), color.opacity(0)]),
                                                      startPoint: CGPoint(x: x, y: y - 10),
                                                      endPoint: CGPoint(x: x, y: y + 40)))
                }
            }
            for i in 0..<22 {
                dot(seed(i, 1) * w, seed(i, 2) * h * 0.6, 0.6 + seed(i, 3), .white.opacity(0.45 + 0.35 * sin(t * 0.6 + Double(i) * 3)))
            }
        }
        if rank == .summit {
            func ridge(_ points: [(Double, Double)], _ color: Color) {
                var path = Path()
                path.addLines(points.map { CGPoint(x: $0.0 * w, y: h - $0.1) })
                path.closeSubpath()
                canvas.fill(path, with: .color(color))
            }
            ridge([(0.45, 0), (0.6, 40), (0.66, 25), (0.75, 52), (0.83, 28), (0.91, 42), (1, 15), (1, 0)],
                  Color(red: 0.27, green: 0.2, blue: 0.45))
            ridge([(0.52, 0), (0.66, 23), (0.73, 13), (0.83, 33), (0.91, 15), (1, 25), (1, 0)],
                  Color(red: 0.16, green: 0.11, blue: 0.3))
            // A shooting star now and then.
            let p = t.truncatingRemainder(dividingBy: 12) / 1.8
            if p < 1 {
                let end = CGPoint(x: w * (0.3 + p * 0.55), y: 5 + p * 40)
                let start = CGPoint(x: end.x - 55, y: end.y - 9)
                var path = Path()
                path.move(to: start)
                path.addLine(to: end)
                canvas.stroke(path, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(sin(p * .pi))]),
                                                          startPoint: start, endPoint: end), lineWidth: 1.5)
            }
        }
        // Snow. The higher the rank up to the snowman, the more of it.
        let flakes = [18, 28, 40, 14, 24][rank.rawValue] * (h > 100 ? 2 : 1)
        for i in 0..<flakes {
            let depth = 0.3 + seed(i, 5) * 0.7
            let drift = sin(t * 0.4 + Double(i)) * 8 + t * (rank == .snowman ? 7 : 1.5) * depth
            let x = (seed(i, 6) * w + drift).truncatingRemainder(dividingBy: w + 6) - 3
            let y = (seed(i, 7) * (h + 10) + t * (4 + depth * 7)).truncatingRemainder(dividingBy: h + 10) - 5
            dot(x, y, 0.5 + depth * 1.7, .white.opacity(0.2 + depth * 0.45))
        }
        if rank == .ball {
            // A snowball rolls across and grows.
            let p = t.truncatingRemainder(dividingBy: 16) / 16
            let r = 4.5 + p * 9
            let x = w * 0.15 + p * w, y = h - r
            for i in 1..<10 { dot(x - Double(i) * 9, h - 3, 2.5 - Double(i) * 0.2, .white.opacity(0.35 - Double(i) * 0.03)) }
            dot(x, y, r, Color(red: 0.92, green: 0.96, blue: 1).opacity(0.75))
            for i in 0..<3 {
                let angle = p * 14 + Double(i) * 2
                dot(x + cos(angle) * r * 0.55, y + sin(angle) * r * 0.55, r * 0.12, Color(red: 0.62, green: 0.75, blue: 0.91))
            }
        }
        if rank == .snowman {
            for i in 0..<9 {
                let glow = sin(t * 0.8 + Double(i) * 2.3)
                guard glow > 0 else { continue }
                let x = w * (0.25 + seed(i, 11) * 0.7), y = 8 + seed(i, 12) * (h - 16)
                let color = Color(red: 1, green: 0.91, blue: 0.66)
                dot(x, y, 1.5, color.opacity(glow))
                dot(x, y, 4.5, color.opacity(glow * 0.2))
            }
        }
    }
}
