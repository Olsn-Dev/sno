import SwiftUI

private enum MathAxis: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
}

extension VerticalAlignment {
    /// The height of a minus sign or a fraction bar, which the parts of a formula line up on.
    fileprivate static let mathAxis = VerticalAlignment(MathAxis.self)
}

/// A formula on its own line. Falls back to the source text when it cannot be drawn.
struct FormulaView: View {
    let source: String
    @Environment(\.textScale) private var scale

    var body: some View {
        if let node = MathMarkup.parse(source) {
            ScrollView(.horizontal) {
                MathNodeView(node: node, size: 17 * scale.drawing)
                    .fixedSize()
                    .padding(.vertical, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: node.linear))
        } else {
            Text(verbatim: source).font(.code(13)).textSelection(.enabled)
        }
    }
}

private struct MathNodeView: View {
    let node: MathNode
    let size: CGFloat

    var body: some View {
        switch node {
        case .symbol(let text, let italic):
            Text(verbatim: text)
                .font(.system(size: size, design: .serif))
                .italic(italic)
                .alignmentGuide(.mathAxis) { $0[.firstTextBaseline] - size * 0.27 }
        case .row(let nodes):
            HStack(alignment: .mathAxis, spacing: 0) {
                ForEach(nodes.indices, id: \.self) { MathNodeView(node: nodes[$0], size: size) }
            }
        case .fraction(let top, let bottom):
            VStack(spacing: 2) {
                MathNodeView(node: top, size: size * 0.92).padding(.horizontal, 3)
                Rectangle().frame(height: 1)
                    .alignmentGuide(.mathAxis) { $0[VerticalAlignment.center] }
                MathNodeView(node: bottom, size: size * 0.92).padding(.horizontal, 3)
            }
            .fixedSize()
            .padding(.horizontal, 2)
        case .script(let base, let sub, let sup):
            HStack(alignment: .mathAxis, spacing: 1) {
                MathNodeView(node: base, size: size)
                VStack(alignment: .leading, spacing: 0) {
                    if let sup { MathNodeView(node: sup, size: size * 0.7) }
                    if let sub { MathNodeView(node: sub, size: size * 0.7) }
                }
                // A lone exponent sits above the axis and a lone index below it.
                .alignmentGuide(.mathAxis) { dimensions in
                    if sub == nil { dimensions.height - size * 0.08 }
                    else if sup == nil { size * 0.08 }
                    else { dimensions.height / 2 }
                }
            }
        case .root(let content, let index):
            MathNodeView(node: content, size: size)
                .padding(.leading, size * 0.65)
                .padding(.trailing, 2)
                .padding(.top, 3)
                .overlay { RadicalShape(width: size * 0.6).stroke(lineWidth: 1) }
                .overlay(alignment: .topLeading) {
                    if let index {
                        MathNodeView(node: index, size: size * 0.55).fixedSize().offset(x: -1, y: -1)
                    }
                }
        }
    }
}

private struct RadicalShape: Shape {
    let width: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.1))
        path.addLine(to: CGPoint(x: rect.minX + width * 0.3, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + width * 0.6, y: rect.maxY - 1))
        path.addLine(to: CGPoint(x: rect.minX + width, y: rect.minY + 1))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 1))
        return path
    }
}
