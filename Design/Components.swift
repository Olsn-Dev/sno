import SwiftUI

struct Card<Content: View>: View {
    var dark = false
    var padding: CGFloat = 22
    @ViewBuilder var content: Content

    var body: some View {
        let inner = content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        if dark {
            inner.background(Color.ink, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .foregroundStyle(.white)
        } else {
            inner.frost()
        }
    }
}

struct PageHeader<Trailing: View>: View {
    let title: Text
    var subtitle: Text?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                title.font(.app(46, .light))
                subtitle?.font(.app(14)).foregroundStyle(Color.muted)
            }
            Spacer()
            trailing
        }
    }
}

struct PillButton: View {
    enum Style { case dark, light, gold }
    let title: LocalizedStringKey
    var icon: String?
    var style: Style = .light
    let action: () -> Void
    @Environment(\.accent) private var accent

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.app(13, .medium))
            .padding(.horizontal, 18)
            .frame(height: 38)
            .foregroundStyle(style == .dark ? Color.white : .ink)
            .background(style == .dark ? Color.ink : style == .gold ? accent : .white.opacity(0.6), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct CircleButton: View {
    let icon: String
    let label: LocalizedStringKey
    var selected = false
    var size: CGFloat = 44
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.34, weight: .medium))
                .frame(width: size, height: size)
                .foregroundStyle(selected ? Color.white : .ink)
                .background(selected ? Color.ink : .white.opacity(0.55), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.7)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Capsule segmented control used by the top bar filters and settings.
struct CapsulePicker<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> Text

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                Button { selection = option } label: {
                    title(option)
                        .font(.app(13, .medium))
                        .padding(.horizontal, 15)
                        .frame(height: 34)
                        .foregroundStyle(selection == option ? Color.white : .ink)
                        .background(selection == option ? Color.ink : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.white.opacity(0.45), in: Capsule())
    }
}

struct Badge: View {
    let count: Int
    @Environment(\.accent) private var accent

    var body: some View {
        Text(count, format: .number)
            .font(.app(10, .bold))
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(accent, in: Capsule())
    }
}

struct Avatar: View {
    let name: String
    var size: CGFloat = 38
    var fill: Color = .ink

    var body: some View {
        Text(verbatim: name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined())
            .font(.app(size * 0.32, .semibold))
            .foregroundStyle(fill == .ink || fill == .gray ? Color.white : .ink)
            .frame(width: size, height: size)
            .background(fill, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
    }
}

/// Diagonal hatch for secondary values.
struct Hatch: View {
    var body: some View {
        Canvas { context, size in
            var x = -size.height
            while x < size.width {
                var line = Path()
                line.move(to: CGPoint(x: x, y: size.height))
                line.addLine(to: CGPoint(x: x + size.height, y: 0))
                context.stroke(line, with: .color(Color.ink.opacity(0.16)), lineWidth: 1.5)
                x += 8
            }
        }
        .background(.white.opacity(0.3))
    }
}

struct PillBar: View {
    let fraction: Double
    var fill: Color = .ink
    var width: CGFloat = 30
    var track = true

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if track { Capsule().fill(.white.opacity(0.35)) }
                Capsule().fill(fill)
                    .frame(height: max(width, geo.size.height * min(1, max(0, fraction))))
            }
        }
        .frame(width: width)
    }
}

/// Progress ring with tick marks.
struct TickRing: View {
    let progress: Double
    @Environment(\.accent) private var accent

    var body: some View {
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) / 2 - 12
                for index in 0..<48 {
                    let angle = Double(index) / 48 * 2 * .pi
                    var tick = Path()
                    tick.move(to: CGPoint(x: center.x + cos(angle) * (radius - 8), y: center.y + sin(angle) * (radius - 8)))
                    tick.addLine(to: CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius))
                    context.stroke(tick, with: .color(Color.ink.opacity(0.28)), lineWidth: 1.2)
                }
            }
            Circle()
                .trim(from: 0, to: progress)
                .stroke(accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(5)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct CheckCircle: View {
    let done: Bool
    var onDark = false
    let action: () -> Void
    @Environment(\.accent) private var accent

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(done ? accent : (onDark ? .white.opacity(0.14) : .ink.opacity(0.12)))
                if done { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.ink) }
            }
            .frame(width: 22, height: 22)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? "Markera som ej klar" : "Markera som klar")
    }
}
