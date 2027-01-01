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
            inner.background(Paint.strong, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .foregroundStyle(Paint.onStrong)
        } else {
            inner.frost()
        }
    }
}

/// Every page starts with Snø, who can be asked from there, next to the title.
struct PageHeader<Trailing: View>: View {
    @Environment(AppState.self) private var state
    let title: Text
    var subtitle: Text?
    /// Something that stands right after the greeting.
    var aside: AnyView?
    /// Keeps the greeting on one line, so that it is the buttons that give way when room is short.
    var keepsTitle = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        if keepsTitle {
            // The buttons stand beside the greeting when there is room, and otherwise on a row of their own.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 12) {
                    greeting
                    Spacer()
                    trailing.fixedSize()
                }
                VStack(alignment: .trailing, spacing: 12) {
                    HStack(alignment: .bottom, spacing: 12) {
                        greeting
                        Spacer(minLength: 0)
                    }
                    trailing
                }
            }
        } else {
            HStack(alignment: .bottom, spacing: 12) {
                greeting
                Spacer()
                trailing
            }
        }
    }

    @ViewBuilder private var greeting: some View {
        Button { state.overlay = .clade } label: {
            Mascot(pose: state.mascotPose, size: 92).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text("Fråga Snø"))
        .accessibilityLabel(Text("Fråga Snø"))
        VStack(alignment: .leading, spacing: 4) {
            title.font(.app(46, .light))
            subtitle?.font(.app(14)).foregroundStyle(Paint.muted)
        }
        .fixedSize(horizontal: keepsTitle, vertical: false)
        aside.padding(.leading, 12)
    }
}

struct PillButton: View {
    enum Style { case dark, light, gold }
    let title: LocalizedStringKey
    var icon: String?
    var style: Style = .light
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.app(13, .medium))
            .padding(.horizontal, 18)
            .frame(height: 38)
            .foregroundStyle(style == .dark ? Paint.onStrong : style == .gold ? .onAccent : .ink)
            .background(style == .dark ? Paint.strong : style == .gold ? .accent : .surface.opacity(0.85), in: Capsule())
            .overlay(Capsule().strokeBorder(style == .light ? Paint.line : .clear))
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
                .foregroundStyle(selected ? Paint.onStrong : .ink)
                .background(selected ? Paint.strong : .surface.opacity(0.8), in: Circle())
                .overlay(Circle().strokeBorder(Paint.line))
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
                        .foregroundStyle(selection == option ? Paint.onStrong : .ink)
                        .background(selection == option ? Paint.strong : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Paint.surface.opacity(0.45), in: Capsule())
    }
}

struct Badge: View {
    let count: Int

    var body: some View {
        Text(count, format: .number)
            .font(.app(10, .bold))
            .foregroundStyle(Paint.onAccent)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Paint.accent, in: Capsule())
    }
}

struct Avatar: View {
    let name: String
    var size: CGFloat = 38
    var fill: Paint = .strong

    var body: some View {
        Text(verbatim: name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined())
            .font(.app(size * 0.32, .semibold))
            .foregroundStyle(fill == .accent ? Paint.onAccent : .onStrong)
            .frame(width: size, height: size)
            .background(fill, in: Circle())
            .overlay(Circle().strokeBorder(Paint.line, lineWidth: 1.5))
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
                context.stroke(line, with: .style(Paint.ink.opacity(0.18)), lineWidth: 1.5)
                x += 8
            }
        }
        .background(Paint.inset)
    }
}

struct PillBar: View {
    let fraction: Double
    var fill: Paint = .strong
    var width: CGFloat = 30
    var track = true

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if track { Capsule().fill(Paint.inset) }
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
                    context.stroke(tick, with: .style(Paint.ink.opacity(0.28)), lineWidth: 1.2)
                }
            }
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Paint.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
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

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(done ? Paint.accent : (onDark ? .onStrong.opacity(0.16) : .ink.opacity(0.12)))
                if done { Image(systemName: "checkmark").font(.icon(10, .bold)).foregroundStyle(Paint.onAccent) }
            }
            .frame(width: 26, height: 26)
            // Easier to hit than it looks, without taking more room. Little in height, as the rows lie close.
            .padding(.horizontal, 6).padding(.vertical, 2)
            .contentShape(Rectangle())
            .padding(.horizontal, -6).padding(.vertical, -2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? "Markera som ej klar" : "Markera som klar")
    }
}
