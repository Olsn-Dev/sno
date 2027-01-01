import SwiftUI

/// The look of a place to type in, the same everywhere.
private struct FieldStyle: ViewModifier {
    var radius: CGFloat
    @FocusState private var focused: Bool
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .textFieldStyle(.plain)
            .focused($focused)
            .font(.app(13))
            .padding(.horizontal, 14).padding(.vertical, 10)
            // The line that shows where one is typing has the colour of the text, which stands out in every theme.
            .tint(theme.ink)
            // A deeper ground while typing, so that the text and the line are easy to see.
            .background(focused ? AnyShapeStyle(theme.isDark ? Color.black.opacity(0.32) : .white.opacity(0.9))
                        : AnyShapeStyle(Paint.inset), in: shape)
            .overlay(shape.strokeBorder(focused ? Paint.accentInk : Paint.line, lineWidth: focused ? 2 : 1))
    }
}

extension View {
    func snoField(radius: CGFloat = 16) -> some View { modifier(FieldStyle(radius: radius)) }
}

/// A date, and a time if asked for, chosen in the app's own calendar.
struct DateField: View {
    let label: LocalizedStringKey
    @Binding var date: Date
    var withTime = false
    /// No date is chosen yet, so none is shown. The calendar still opens on `date`.
    var unset = false
    @State private var open = false
    @State private var month = Date.now

    private var calendar: Calendar { Swedish.calendar }

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
            Button {
                month = date
                open = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                    if unset {
                        Text("Välj datum")
                    } else {
                        Text(verbatim: Swedish.string(date, .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                             + (withTime ? " · " + Swedish.time(date) : ""))
                    }
                }
                .font(.app(13, .medium))
                .padding(.horizontal, 14).frame(height: 34)
                .background(Paint.inset, in: Capsule())
                .overlay(Capsule().strokeBorder(open ? Paint.accentInk : Paint.line))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $open, arrowEdge: .bottom) { picker.inOwnWindow() }
        }
    }

    /// The weeks of a month, Monday first, with nil where a day belongs to another month.
    static func days(of month: Date, calendar: Calendar = Swedish.calendar) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let count = calendar.range(of: .day, in: .month, for: month)?.count else { return [] }
        let lead = (calendar.component(.weekday, from: interval.start) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: lead)
            + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: interval.start) }
    }

    /// Another day at the same time of day.
    static func moving(_ date: Date, to day: Date, calendar: Calendar = Swedish.calendar) -> Date {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day) ?? day
    }

    var picker: some View {
        VStack(spacing: 10) {
            HStack {
                arrow("chevron.left", "Föregående månad", -1)
                Spacer()
                Text(verbatim: Swedish.string(month, .dateTime.month(.wide).year()).capitalized).font(.app(14, .semibold))
                Spacer()
                arrow("chevron.right", "Nästa månad", 1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array(["M", "T", "O", "T", "F", "L", "S"].enumerated()), id: \.offset) { _, name in
                    Text(verbatim: name).font(.app(11)).foregroundStyle(.secondary)
                }
                ForEach(Array(Self.days(of: month).enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayButton(day)
                    } else {
                        Color.clear.frame(width: 32, height: 32)
                    }
                }
            }
            if withTime {
                HStack(spacing: 6) {
                    Text("Klockan").font(.app(13))
                    Spacer()
                    timeMenu(.hour, values: Array(0...23))
                    Text(verbatim: ":")
                    timeMenu(.minute, values: Array(stride(from: 0, to: 60, by: 5)))
                }
            }
        }
        .padding(16)
        .frame(width: 280)
    }

    private func arrow(_ icon: String, _ label: LocalizedStringKey, _ step: Int) -> some View {
        Button { month = calendar.date(byAdding: .month, value: step, to: month) ?? month } label: {
            Image(systemName: icon).frame(width: 30, height: 30).background(.quaternary, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func dayButton(_ day: Date) -> some View {
        let chosen = calendar.isDate(day, inSameDayAs: date)
        return Button {
            date = Self.moving(date, to: day)
            if !withTime { open = false }
        } label: {
            Text(verbatim: "\(calendar.component(.day, from: day))")
                .font(.app(12, chosen ? .semibold : .regular))
                .foregroundStyle(chosen ? AnyShapeStyle(Paint.onAccent) : AnyShapeStyle(.primary))
                .frame(width: 32, height: 32)
                .background(chosen ? AnyShapeStyle(Paint.accent) : AnyShapeStyle(.clear), in: Circle())
                .overlay(Circle().strokeBorder(calendar.isDateInToday(day) ? Paint.accentInk : Paint.clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func timeMenu(_ unit: Calendar.Component, values: [Int]) -> some View {
        let current = calendar.component(unit, from: date)
        return PillMenu {
            ForEach(values, id: \.self) { value in
                Button(String(format: "%02d", value)) {
                    let hour = unit == .hour ? value : calendar.component(.hour, from: date)
                    let minute = unit == .minute ? value : calendar.component(.minute, from: date)
                    date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date
                }
            }
        } label: {
            Text(verbatim: String(format: "%02d", current))
        }
    }
}
