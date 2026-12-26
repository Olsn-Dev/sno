import SwiftUI

/// Winter landscape drawn in code, one variant per theme.
struct SnowBackground: View {
    var theme: Theme
    var glow: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
            if glow { lights }
            Canvas { context, size in
                if theme.isDark { drawStars(&context, size) }
                context.fill(hill(size, start: 0.80, first: (0.20, 0.64), second: (0.55, 0.92), end: 0.72),
                             with: .color(farHill))
                context.fill(hill(size, start: 0.92, first: (0.30, 0.76), second: (0.68, 1.00), end: 0.88),
                             with: .color(nearHill))
                if theme.kind == .stugan { drawKnit(&context, size) }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var sky: [Color] {
        switch theme.kind {
        case .nysno: [Color(hex: 0xBFD6F0), Color(hex: 0xEEF4FC)]
        case .polarnatt: [Color(hex: 0x080E20), Color(hex: 0x1A2949)]
        case .stugan: [Color(hex: 0xE3D5BA), Color(hex: 0xF6F0E3)]
        }
    }

    private var farHill: Color {
        switch theme.kind {
        case .nysno: Color(hex: 0xDFEAF8)
        case .polarnatt: Color(hex: 0x22345A)
        case .stugan: Color(hex: 0xF1EADB)
        }
    }

    private var nearHill: Color {
        switch theme.kind {
        case .nysno: .white
        case .polarnatt: Color(hex: 0x2C406B)
        case .stugan: Color(hex: 0xFFFDF8)
        }
    }

    @ViewBuilder private var lights: some View {
        switch theme.kind {
        case .polarnatt:
            glowSpot(Color(hex: 0x5EE6BE).opacity(0.34), x: 0.72, y: 0.08)
            glowSpot(Color(hex: 0x7A8CFF).opacity(0.30), x: 0.24, y: 0.02)
        case .nysno:
            glowSpot(.white.opacity(0.8), x: 0.75, y: 0.15)
        case .stugan:
            glowSpot(Color(hex: 0xF2C46B).opacity(0.35), x: 0.72, y: 0.18)
        }
    }

    private func glowSpot(_ color: Color, x: Double, y: Double) -> some View {
        RadialGradient(colors: [color, .clear], center: .init(x: x, y: y), startRadius: 0, endRadius: 620)
    }

    private func hill(_ size: CGSize, start: Double, first: (Double, Double), second: (Double, Double),
                      end: Double) -> Path {
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
        var path = Path()
        path.move(to: point(0, start))
        path.addCurve(to: point(1, end), control1: point(first.0, first.1), control2: point(second.0, second.1))
        path.addLine(to: point(1, 1))
        path.addLine(to: point(0, 1))
        path.closeSubpath()
        return path
    }

    private func drawStars(_ context: inout GraphicsContext, _ size: CGSize) {
        for index in 0..<90 {
            // Fixed irrational steps spread the stars evenly and keep them still between redraws.
            let x = (Double(index) * 0.618034).truncatingRemainder(dividingBy: 1)
            let y = (Double(index) * 0.414214).truncatingRemainder(dividingBy: 1) * 0.7
            let radius = index % 7 == 0 ? 1.4 : 0.8
            let frame = CGRect(x: x * size.width, y: y * size.height, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: frame), with: .color(.white.opacity(0.5)))
        }
    }

    /// A band like the edge of a knitted sweater along the bottom of the window.
    private func drawKnit(_ context: inout GraphicsContext, _ size: CGSize) {
        let step = 14.0, height = 12.0
        var x = 0.0, index = 0
        while x < size.width {
            var diamond = Path()
            diamond.move(to: CGPoint(x: x + step / 2, y: size.height - height))
            diamond.addLine(to: CGPoint(x: x + step, y: size.height - height / 2))
            diamond.addLine(to: CGPoint(x: x + step / 2, y: size.height))
            diamond.addLine(to: CGPoint(x: x, y: size.height - height / 2))
            diamond.closeSubpath()
            context.fill(diamond, with: .color(Color(hex: index % 2 == 0 ? 0xB93D35 : 0x16233F)))
            x += step
            index += 1
        }
    }
}
