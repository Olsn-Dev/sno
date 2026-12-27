import SwiftUI

/// A drop-down that looks like the rest of Snø. The list that opens is still the Mac's own.
struct PillMenu<Content: View, Label: View>: View {
    var selected = false
    @ViewBuilder let content: Content
    @ViewBuilder let label: Label

    var body: some View {
        Menu {
            content
        } label: {
            HStack(spacing: 7) {
                label
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }
            .font(.app(13, .medium))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: 38)
            .foregroundStyle(selected ? Paint.onStrong : .ink)
            .background(selected ? Paint.strong : .surface.opacity(0.85), in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? .clear : Paint.line))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

/// One choice out of several, shown as a pill with the choice written on it. The list ticks the chosen one.
struct PillPicker<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let options: [Value]
    let name: (Value) -> String
    var width: CGFloat = 320

    var body: some View {
        PillMenu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.self) { Text(verbatim: name($0)).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(title).foregroundStyle(Paint.muted)
            Text(verbatim: short(name(selection)))
        }
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: name(selection)))
    }

    /// The pill takes the width of its text, so a long name is cut here.
    private func short(_ text: String) -> String {
        let limit = Int(width / 8)
        return text.count > limit ? text.prefix(limit - 1) + "…" : text
    }
}
