import SwiftUI

/// A figure from an answer, in the colours of the theme.
struct FigureCard: View {
    let figure: Figure

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FigureView(figure: figure)
            Label("Ritad av Snø. Kontrollera figuren.", systemImage: "pencil.and.outline")
                .font(.app(11)).foregroundStyle(Paint.muted)
        }
        .padding(14)
        .frame(maxWidth: 860, alignment: .leading)
        .background(Paint.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Paint.line))
    }
}

struct FigureView: View {
    let figure: Figure
    @Environment(\.textScale) private var scale

    var body: some View {
        Canvas { context, size in
            // The whole figure grows with the text, so that its labels keep their places.
            var context = context
            context.scaleBy(x: scale.drawing, y: scale.drawing)
            let size = CGSize(width: size.width / scale.drawing, height: size.height / scale.drawing)
            let pen = FigurePen(context: context, size: size)
            switch figure.kind {
            case .beam: pen.beam(figure)
            case .graph: pen.graph(figure)
            case .flow: pen.flow(figure)
            case .sketch: pen.sketch(figure)
            }
        }
        .modifier(FigureSize(figure: figure, scale: scale.drawing))
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: figure.title))
        .accessibilityAddTraits(.isImage)
        .help(Text(verbatim: figure.title))
    }
}

/// A sketch keeps its proportions. The others have the height they need.
private struct FigureSize: ViewModifier {
    let figure: Figure
    let scale: CGFloat

    func body(content: Content) -> some View {
        switch figure.kind {
        case .beam: content.frame(height: 262 * scale)
        case .graph: content.frame(height: 270 * scale)
        case .flow: content.frame(height: CGFloat((figure.boxes?.map(\.row).max() ?? 0) + 1) * 92 * scale)
        case .sketch: content.aspectRatio(100 / FigurePen.height(of: figure), contentMode: .fit)
        }
    }
}

private struct FigurePen {
    let context: GraphicsContext
    let size: CGSize

    static func height(of figure: Figure) -> Double { min(80, max(30, figure.height ?? 60)) }

    // MARK: Strokes

    private func stroke(_ path: Path, _ paint: Paint, _ width: Double = 1.5, dashed: Bool = false) {
        context.stroke(path, with: .style(paint),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dashed ? [5, 5] : []))
    }

    private func line(_ points: [CGPoint], _ paint: Paint, _ width: Double = 1.5, dashed: Bool = false) {
        stroke(Path { $0.addLines(points) }, paint, width, dashed: dashed)
    }

    private func head(at tip: CGPoint, from tail: CGPoint, _ paint: Paint, size: Double = 12) {
        let length = hypot(tip.x - tail.x, tip.y - tail.y)
        guard length > 0.5 else { return }
        let x = (tip.x - tail.x) / length, y = (tip.y - tail.y) / length
        let back = CGPoint(x: tip.x - x * size, y: tip.y - y * size)
        context.fill(Path { path in
            path.addLines([tip, CGPoint(x: back.x - y * size * 0.55, y: back.y + x * size * 0.55),
                           CGPoint(x: back.x + y * size * 0.55, y: back.y - x * size * 0.55)])
            path.closeSubpath()
        }, with: .style(paint))
    }

    private func arrow(_ tail: CGPoint, _ tip: CGPoint, _ paint: Paint, _ width: Double = 3, dashed: Bool = false) {
        let length = hypot(tip.x - tail.x, tip.y - tail.y)
        guard length > 0.5 else { return }
        // The line stops inside the head, so that the tip stays sharp.
        let size = min(12, length * 0.6), share = (length - size * 0.8) / length
        line([tail, CGPoint(x: tail.x + (tip.x - tail.x) * share, y: tail.y + (tip.y - tail.y) * share)], paint, width, dashed: dashed)
        head(at: tip, from: tail, paint, size: size)
    }

    // MARK: Text

    private func resolved(_ text: String, _ paint: Paint, _ size: Double, _ weight: Font.Weight = .semibold) -> GraphicsContext.ResolvedText {
        context.resolve(Text(verbatim: String(text.prefix(80))).font(.system(size: size, weight: weight, design: .rounded)).foregroundStyle(paint))
    }

    /// Text at a point, moved inwards when it would fall outside the figure.
    private func write(_ text: String, at point: CGPoint, _ anchor: UnitPoint = .center, _ paint: Paint = .ink,
                       size fontSize: Double = 13) {
        let text = resolved(text, paint, fontSize)
        let box = text.measure(in: CGSize(width: size.width, height: 200))
        let x = min(max(point.x - box.width * anchor.x, 0), max(0, size.width - box.width))
        let y = min(max(point.y - box.height * anchor.y, 0), max(0, size.height - box.height))
        context.draw(text, in: CGRect(origin: CGPoint(x: x, y: y), size: box))
    }

    private func width(_ text: String, _ fontSize: Double) -> Double {
        resolved(text, .ink, fontSize).measure(in: CGSize(width: 1_000, height: 200)).width
    }

    private func number(_ value: Double) -> String {
        // Rounding may leave a minus sign on nothing.
        (value == 0 ? 0 : value).formatted(.number.precision(.significantDigits(1...4)).locale(Swedish.locale))
    }

    // MARK: Beam

    func beam(_ figure: Figure) {
        let length = figure.length ?? 1, supports = figure.supports ?? [], loads = figure.loads ?? []
        let left = size.width * 0.12, right = size.width * 0.88, top = 106.0, thickness = 14.0, bottom = top + thickness
        func x(_ place: Double) -> Double { left + (right - left) * place / length }

        let body = Path(roundedRect: CGRect(x: left, y: top, width: right - left, height: thickness), cornerRadius: 3)
        context.fill(body, with: .style(Paint.ink.opacity(0.22)))
        stroke(body, .ink.opacity(0.75))

        for support in supports {
            let at = x(support.at)
            if support.type == .fixed {
                // The wall stands outside the end that is nearer.
                let outward = support.at > length / 2 ? 1.0 : -1.0
                line([CGPoint(x: at, y: top - 20), CGPoint(x: at, y: bottom + 20)], .ink, 2.5)
                for step in 0..<6 {
                    let y = top - 20 + Double(step) * 10
                    line([CGPoint(x: at, y: y), CGPoint(x: at + outward * 9, y: y + 9)], .ink.opacity(0.6), 1.2)
                }
            } else {
                let base = bottom + 21
                stroke(Path { path in
                    path.addLines([CGPoint(x: at, y: bottom + 1), CGPoint(x: at - 12, y: base), CGPoint(x: at + 12, y: base)])
                    path.closeSubpath()
                }, .ink.opacity(0.75))
                if support.type == .roller {
                    line([CGPoint(x: at - 14, y: base + 5), CGPoint(x: at + 14, y: base + 5)], .ink.opacity(0.75))
                }
            }
            if let label = support.label, !label.isEmpty {
                let start = bottom + (support.type == .fixed ? 24 : 30)
                arrow(CGPoint(x: at, y: start + 42), CGPoint(x: at, y: start), .accentInk)
                let inward = support.at > length / 2
                write(label, at: CGPoint(x: at + (inward ? -12 : 12), y: start + 28), inward ? .trailing : .leading, .accentInk)
            }
        }

        // Labels side by side go on two heights when they stand close.
        var ends = [-Double.infinity, -Double.infinity]
        for load in loads.sorted(by: { $0.at < $1.at }) {
            let at = x(load.at)
            var middle = at
            switch load.type {
            case .force:
                if load.up == true {
                    arrow(CGPoint(x: at, y: top - 2), CGPoint(x: at, y: 44), .warning)
                } else {
                    arrow(CGPoint(x: at, y: 44), CGPoint(x: at, y: top - 2), .warning)
                }
            case .spread:
                let end = x(load.to ?? load.at)
                middle = (at + end) / 2
                let count = max(2, Int((end - at) / 26))
                line([CGPoint(x: at, y: 68), CGPoint(x: end, y: 68)], .warning, 2)
                for step in 0...count {
                    let here = at + (end - at) * Double(step) / Double(count)
                    let high = CGPoint(x: here, y: 68), low = CGPoint(x: here, y: top - 2)
                    if load.up == true { arrow(low, high, .warning, 1.5) } else { arrow(high, low, .warning, 1.5) }
                }
            case .moment:
                let center = CGPoint(x: at, y: top + thickness / 2), radius = 27.0
                let turned = load.counterclockwise == true
                let from = Angle.degrees(turned ? -20 : 200), to = Angle.degrees(turned ? 200 : -20)
                stroke(Path { $0.addArc(center: center, radius: radius, startAngle: from, endAngle: to, clockwise: turned) }, .warning, 2.5)
                func on(_ angle: Angle) -> CGPoint {
                    CGPoint(x: center.x + cos(angle.radians) * radius, y: center.y + sin(angle.radians) * radius)
                }
                head(at: on(to + .degrees(turned ? -12 : 12)), from: on(to + .degrees(turned ? 14 : -14)), .warning)
            }
            guard let label = load.label, !label.isEmpty else { continue }
            let half = width(label, 13) / 2 + 5
            let low = load.type == .force ? 30.0 : load.type == .spread ? 54 : 72
            let row = middle - half > ends[0] ? 0 : 1
            ends[row] = middle + half
            write(label, at: CGPoint(x: middle, y: row == 0 ? low : low - 18), .center, .warning)
        }

        // The distances are measured here, so they always agree with the drawing.
        let y = size.height - 32
        let places = ([0, length] + supports.map(\.at) + loads.map(\.at) + loads.compactMap(\.to)).sorted()
            .reduce(into: [Double]()) { if $1 - ($0.last ?? -.infinity) > length * 1e-6 { $0.append($1) } }
        line([CGPoint(x: left, y: y), CGPoint(x: right, y: y)], .muted)
        for place in places { line([CGPoint(x: x(place), y: y - 5), CGPoint(x: x(place), y: y + 5)], .muted) }
        var last = -Double.infinity
        for (from, to) in zip(places, places.dropFirst()) {
            let text = [number(to - from), figure.unit ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            let middle = (x(from) + x(to)) / 2, half = width(text, 12) / 2 + 3
            // A narrow part has its text above the line, where the next one does not reach it.
            let crowded = middle - half < last
            if !crowded { last = middle + half }
            write(text, at: CGPoint(x: middle, y: crowded ? y - 15 : y + 16), .center, .muted, size: 12)
        }
    }

    // MARK: Graph

    func graph(_ figure: Figure) {
        let curves = figure.curves ?? [], marks = figure.marks ?? []
        let paints: [Paint] = [.accentInk, .warning, .art, .ink]
        let all = curves.flatMap(\.points) + marks.map(\.at)
        func range(_ values: [Double]) -> ClosedRange<Double> {
            var low = values.min() ?? 0, high = values.max() ?? 1
            // Zero belongs in the picture unless the values lie far from it.
            if low > 0, low < high * 0.6 { low = 0 }
            if high < 0, high > low * 0.6 { high = 0 }
            if high - low < 1e-12 { return (low - 1)...(high + 1) }
            return low...high
        }
        let xs = range(all.map { $0[0] })
        var ys = range(all.map { $0[1] })
        // Room for the labels over the highest point.
        if !marks.isEmpty { ys = ys.lowerBound...(ys.upperBound + (ys.upperBound - ys.lowerBound) * 0.16) }
        let ticks = figure.ticks != false
        func steps(_ range: ClosedRange<Double>) -> [Double] {
            let raw = (range.upperBound - range.lowerBound) / 4
            let power = pow(10, floor(log10(raw)))
            let step = ([1, 2, 2.5, 5, 10].first { $0 * power >= raw } ?? 10) * power
            let first = (range.lowerBound / step).rounded(.up), last = (range.upperBound / step).rounded(.down)
            guard step > 0, last >= first, last - first < 20 else { return [] }
            return stride(from: first, through: last, by: 1).map { $0 * step }
        }
        let side = ticks ? (steps(ys).map { width(number($0), 11) }.max() ?? 20) + 12 : 14
        let plot = CGRect(x: side, y: 44, width: max(40, size.width - side - 18), height: size.height - 44 - (ticks ? 44 : 28))
        func at(_ point: [Double]) -> CGPoint {
            CGPoint(x: plot.minX + plot.width * (point[0] - xs.lowerBound) / (xs.upperBound - xs.lowerBound),
                    y: plot.maxY - plot.height * (point[1] - ys.lowerBound) / (ys.upperBound - ys.lowerBound))
        }

        if ticks {
            for value in steps(xs) {
                let x = at([value, 0]).x
                line([CGPoint(x: x, y: plot.minY), CGPoint(x: x, y: plot.maxY)], .line, 1)
                write(number(value), at: CGPoint(x: x, y: plot.maxY + 13), .center, .muted, size: 11)
            }
            for value in steps(ys) {
                let y = at([0, value]).y
                line([CGPoint(x: plot.minX, y: y), CGPoint(x: plot.maxX, y: y)], .line, 1)
                write(number(value), at: CGPoint(x: plot.minX - 7, y: y), .trailing, .muted, size: 11)
            }
        }
        // The axes stand at zero when it is in the picture.
        let zero = at([xs.contains(0) ? 0 : xs.lowerBound, ys.contains(0) ? 0 : ys.lowerBound])
        arrow(CGPoint(x: plot.minX, y: zero.y), CGPoint(x: plot.maxX + 12, y: zero.y), .ink.opacity(0.75), 1.5)
        arrow(CGPoint(x: zero.x, y: plot.maxY), CGPoint(x: zero.x, y: plot.minY - 12), .ink.opacity(0.75), 1.5)
        if let y = figure.y { write(y, at: CGPoint(x: zero.x, y: 22), .leading, .muted, size: 12) }
        if let x = figure.x { write(x, at: CGPoint(x: plot.maxX, y: size.height - 8), .trailing, .muted, size: 12) }

        for (index, curve) in curves.enumerated() {
            line(curve.points.map(at), paints[index], 2.5, dashed: curve.dashed == true)
        }
        // What the curves are called, in a row above the graph.
        var right = size.width
        for (index, curve) in curves.enumerated().reversed() {
            guard let label = curve.label, !label.isEmpty else { continue }
            let start = right - width(label, 12)
            write(label, at: CGPoint(x: start, y: 8), .leading, .ink, size: 12)
            line([CGPoint(x: start - 22, y: 8), CGPoint(x: start - 7, y: 8)], paints[index], 2.5, dashed: curve.dashed == true)
            right = start - 36
        }
        // Each label takes the first free place around its point, clear of the curves and the other labels.
        let path = curves.flatMap { curve in
            zip(curve.points, curve.points.dropFirst()).flatMap { from, to in
                let from = at(from), to = at(to)
                let count = max(1, Int(hypot(to.x - from.x, to.y - from.y) / 6))
                return (0...count).map { step in
                    let share = Double(step) / Double(count)
                    return CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share)
                }
            }
        }
        var taken: [CGRect] = []
        for mark in marks {
            let point = at(mark.at)
            line([CGPoint(x: point.x, y: point.y), CGPoint(x: point.x, y: zero.y)], .muted, 1, dashed: true)
            context.fill(Path(ellipseIn: CGRect(x: point.x - 4.5, y: point.y - 4.5, width: 9, height: 9)), with: .style(Paint.ink))
            let box = CGSize(width: width(mark.label, 12), height: 16)
            let side: Double = box.width / 2 + 8
            var frames: [CGRect] = []
            for far in [16.0, 34, 52, 70] {
                for (x, y) in [(0, -far), (side, -far), (-side, -far), (side, far), (-side, far), (0, far)] as [(Double, Double)] {
                    let corner = CGPoint(x: point.x + x - box.width / 2, y: point.y + y - box.height / 2)
                    frames.append(CGRect(origin: corner, size: box))
                }
            }
            let room = CGRect(x: plot.minX, y: 30, width: size.width - plot.minX, height: plot.maxY - 30)
            let inside = frames.filter { room.contains($0) }
            let open = inside.filter { frame in !taken.contains { $0.insetBy(dx: -4, dy: -1).intersects(frame) } }
            let frame = open.first { frame in !path.contains { frame.contains($0) } } ?? open.first ?? inside.first ?? frames[0]
            taken.append(frame)
            // Far from its point, a thin line says where the label belongs.
            if abs(frame.midY - point.y) > 20 {
                line([point, CGPoint(x: min(max(point.x, frame.minX), frame.maxX), y: frame.midY < point.y ? frame.maxY : frame.minY)], .muted, 1)
            }
            write(mark.label, at: CGPoint(x: frame.midX, y: frame.midY), .center, size: 12)
        }
    }

    // MARK: Flow

    func flow(_ figure: Figure) {
        let boxes = figure.boxes ?? [], links = figure.links ?? []
        let columns = Double((boxes.map(\.col).max() ?? 0) + 1), rows = Double((boxes.map(\.row).max() ?? 0) + 1)
        let cell = CGSize(width: size.width / columns, height: size.height / rows)
        let box = CGSize(width: min(190, cell.width * 0.66), height: 50)
        let frames = Dictionary(uniqueKeysWithValues: boxes.map { item in
            (item.id, CGRect(x: (Double(item.col) + 0.5) * cell.width - box.width / 2,
                             y: (Double(item.row) + 0.5) * cell.height - box.height / 2, width: box.width, height: box.height))
        })
        /// Where the line from the middle of the box towards a point leaves the box.
        func edge(_ frame: CGRect, towards point: CGPoint) -> CGPoint {
            let x = point.x - frame.midX, y = point.y - frame.midY
            let share = min(x == 0 ? .infinity : (frame.width / 2 + 4) / abs(x), y == 0 ? .infinity : (frame.height / 2 + 4) / abs(y))
            return CGPoint(x: frame.midX + x * share, y: frame.midY + y * share)
        }
        for link in links {
            guard let from = frames[link.from], let to = frames[link.to] else { continue }
            let start = CGPoint(x: from.midX, y: from.midY), end = CGPoint(x: to.midX, y: to.midY)
            let isBlocked = frames.contains { id, frame in
                id != link.from && id != link.to && (1..<20).contains { step in
                    let share = Double(step) / 20
                    return frame.contains(CGPoint(x: start.x + (end.x - start.x) * share, y: start.y + (end.y - start.y) * share))
                }
            }
            // The way back of a pair of links also goes beside, so that both can be seen.
            let isReturn = links.contains { $0.from == link.to && $0.to == link.from } && link.from > link.to
            var middle: CGPoint
            if isBlocked || isReturn {
                let path: [CGPoint]
                if abs(end.y - start.y) < 1 {
                    let y = from.maxY + 14
                    path = [CGPoint(x: start.x, y: from.maxY + 2), CGPoint(x: start.x, y: y), CGPoint(x: end.x, y: y), CGPoint(x: end.x, y: to.maxY + 2)]
                } else {
                    let x = max(from.maxX, to.maxX) + 16
                    path = [CGPoint(x: from.maxX + 2, y: start.y), CGPoint(x: x, y: start.y), CGPoint(x: x, y: end.y), CGPoint(x: to.maxX + 3, y: end.y)]
                }
                line(path, .ink.opacity(0.7), 2)
                head(at: path[3], from: path[2], .ink.opacity(0.7), size: 10)
                middle = CGPoint(x: (path[1].x + path[2].x) / 2, y: (path[1].y + path[2].y) / 2)
            } else {
                let first = edge(from, towards: end), last = edge(to, towards: start)
                arrow(first, last, .ink.opacity(0.7), 2)
                middle = CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2)
                // Beside a standing arrow, above a lying one.
                if abs(last.x - first.x) < abs(last.y - first.y) {
                    if let label = link.label { middle.x += width(label, 11) / 2 + 12 }
                } else {
                    middle.y -= 11
                }
            }
            if let label = link.label, !label.isEmpty { write(label, at: middle, .center, .muted, size: 11) }
        }
        for item in boxes {
            guard let frame = frames[item.id] else { continue }
            let shape = Path(roundedRect: frame, cornerRadius: 14)
            context.fill(shape, with: .style(Paint.accent.opacity(0.22)))
            stroke(shape, .accentInk)
            // Smaller text when the words do not fit.
            let room = CGSize(width: frame.width - 12, height: 400)
            let text = [13.0, 11, 9.5].lazy.map { resolved(item.text, .ink, $0) }
                .first { $0.measure(in: room).height <= frame.height - 6 } ?? resolved(item.text, .ink, 9.5)
            let used = text.measure(in: CGSize(width: room.width, height: frame.height - 6))
            context.draw(text, in: CGRect(x: frame.midX - used.width / 2, y: frame.midY - used.height / 2, width: used.width, height: used.height))
        }
    }

    // MARK: Sketch

    func sketch(_ figure: Figure) {
        let scale = size.width / 100
        for shape in figure.shapes ?? [] {
            let paint: Paint = switch shape.color ?? .ink {
            case .ink: .ink
            case .muted: .muted
            case .accent: .accentInk
            case .load: .warning
            }
            let points = shape.points.map { CGPoint(x: $0[0] * scale, y: $0[1] * scale) }
            let dashed = shape.dashed == true
            let label = shape.label.flatMap { $0.isEmpty ? nil : $0 }
            guard let first = points.first, let last = points.last else { continue }
            let middle = CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2)
            /// Beside the middle of a line, on its upper side.
            func beside(_ text: String, size: Double = 13) {
                let isStanding = abs(last.x - first.x) < abs(last.y - first.y)
                write(text, at: isStanding ? CGPoint(x: middle.x + 9, y: middle.y) : CGPoint(x: middle.x, y: middle.y - 11),
                      isStanding ? .leading : .center, paint, size: size)
            }
            switch shape.type {
            case .line:
                line(points, paint, 2, dashed: dashed)
                if let label { beside(label) }
            case .arrow:
                arrow(first, last, paint, 2.5, dashed: dashed)
                if let label {
                    let length = max(1, hypot(last.x - first.x, last.y - first.y))
                    let x = (first.x - last.x) / length, y = (first.y - last.y) / length
                    write(label, at: CGPoint(x: first.x + x * 7, y: first.y + y * 7), UnitPoint(x: 0.5 - x / 2, y: 0.5 - y / 2), paint)
                }
            case .rect, .circle, .polygon:
                let path: Path
                var center = middle
                switch shape.type {
                case .rect:
                    path = Path(CGRect(x: min(first.x, last.x), y: min(first.y, last.y), width: abs(last.x - first.x), height: abs(last.y - first.y)))
                case .circle:
                    let r = (shape.r ?? 1) * scale
                    path = Path(ellipseIn: CGRect(x: first.x - r, y: first.y - r, width: 2 * r, height: 2 * r))
                default:
                    path = Path { $0.addLines(points); $0.closeSubpath() }
                    center = CGPoint(x: points.map(\.x).reduce(0, +) / Double(points.count), y: points.map(\.y).reduce(0, +) / Double(points.count))
                }
                if !dashed { context.fill(path, with: .style(paint.opacity(0.14))) }
                stroke(path, paint, 2, dashed: dashed)
                if let label { write(label, at: center, .center, paint) }
            case .curve:
                stroke(Self.smooth(points), paint, 2, dashed: dashed)
                if let label { write(label, at: CGPoint(x: last.x + 6, y: last.y), .leading, paint) }
            case .text:
                if let label { write(label, at: first, .center, paint) }
            case .dimension:
                line([first, last], paint, 1.2)
                let length = max(1, hypot(last.x - first.x, last.y - first.y))
                let x = (last.y - first.y) / length * 5, y = (last.x - first.x) / length * 5
                for end in [first, last] { line([CGPoint(x: end.x - x, y: end.y + y), CGPoint(x: end.x + x, y: end.y - y)], paint, 1.2) }
                if let label { beside(label, size: 12) }
            }
        }
    }

    /// A soft line through all the points.
    private static func smooth(_ points: [CGPoint]) -> Path {
        Path { path in
            path.move(to: points[0])
            for index in 0..<(points.count - 1) {
                let before = points[max(0, index - 1)], from = points[index], to = points[index + 1]
                let after = points[min(points.count - 1, index + 2)]
                path.addCurve(to: to, control1: CGPoint(x: from.x + (to.x - before.x) / 6, y: from.y + (to.y - before.y) / 6),
                              control2: CGPoint(x: to.x - (after.x - from.x) / 6, y: to.y - (after.y - from.y) / 6))
            }
        }
    }
}
