import SwiftUI

struct CourseProgressCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let average = state.courses.map(\.progress).reduce(0, +) / Double(max(1, state.courses.count))
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("KURSFRAMSTEG").font(.app(11, .semibold)).foregroundStyle(Paint.muted)
                Text(average, format: .percent.precision(.fractionLength(0))).font(.app(32, .medium))
                HStack(alignment: .bottom) {
                    ForEach(Array(state.courses.prefix(6).enumerated()), id: \.element.id) { index, course in
                        VStack(spacing: 8) {
                            PillBar(fraction: course.progress, fill: index == 0 ? .accent : .strong, width: 28)
                            Text(verbatim: String(course.name.prefix(4))).font(.app(11, index == 0 ? .bold : .regular))
                        }
                        .frame(maxWidth: .infinity)
                        .help(course.name)
                    }
                }
            }
        }
    }
}

struct StudyLoadCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let week = Swedish.week(of: .now)
        let hours = week.map { state.classHours(on: $0) }
        let peak = max(1, hours.max() ?? 1)
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Studiebelastning").font(.app(19, .medium))
                    Spacer()
                    CircleButton(icon: "arrow.up.right", label: "Öppna kalendern", size: 34) { state.page = .calendar }
                }
                HStack(spacing: 10) {
                    Text("\(hours.reduce(0, +).formatted(.number.precision(.fractionLength(0...1)))) h").font(.app(36, .light))
                    Text("schemalagt\nden här veckan").font(.app(12)).foregroundStyle(Paint.muted)
                }
                HStack(alignment: .bottom) {
                    ForEach(week.indices, id: \.self) { index in
                        let today = Swedish.calendar.isDateInToday(week[index])
                        VStack(spacing: 7) {
                            GeometryReader { geo in
                                Capsule()
                                    .fill(today ? Paint.accent : .ink.opacity(hours[index] == peak ? 0.85 : 0.45))
                                    .frame(width: 10, height: max(10, geo.size.height * hours[index] / peak))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            }
                            Circle().fill(Paint.ink.opacity(hours[index] > 0 ? 1 : 0.2)).frame(width: 6, height: 6)
                            Text(verbatim: Swedish.string(week[index], .dateTime.weekday(.narrow))).font(.app(11))
                        }
                    }
                }
            }
        }
    }
}

struct FocusTimerCard: View {
    private static let length: TimeInterval = 25 * 60
    @State private var remaining: TimeInterval = FocusTimerCard.length
    @State private var endsAt: Date?

    var body: some View {
        Card {
            VStack(spacing: 8) {
                HStack {
                    Text("Fokustimer").font(.app(19, .medium))
                    Spacer()
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = endsAt.map { max(0, $0.timeIntervalSince(context.date)) } ?? remaining
                    ZStack {
                        TickRing(progress: 1 - left / Self.length)
                        VStack(spacing: 0) {
                            Mascot(pose: endsAt == nil ? .calm : .determined, size: 54)
                            Text(verbatim: String(format: "%02d:%02d", Int(left.rounded()) / 60, Int(left.rounded()) % 60))
                                .font(.app(34, .medium)).monospacedDigit()
                            Text("Snø vaktar").font(.app(11)).foregroundStyle(Paint.muted)
                        }
                    }
                }
                HStack {
                    CircleButton(icon: endsAt == nil ? "play" : "pause",
                                 label: endsAt == nil ? "Starta" : "Pausa", size: 40, action: toggle)
                    CircleButton(icon: "arrow.counterclockwise", label: "Nollställ", size: 40) {
                        endsAt = nil
                        remaining = Self.length
                    }
                    Spacer()
                }
            }
        }
    }

    private func toggle() {
        if let endsAt {
            remaining = max(0, endsAt.timeIntervalSinceNow)
            self.endsAt = nil
        } else {
            if remaining <= 0 { remaining = Self.length }
            endsAt = .now.addingTimeInterval(remaining)
        }
    }
}

struct StatusSplitCard: View {
    @Environment(AppState.self) private var state

    private func share(_ status: Assignment.Status) -> Double {
        let all = state.courses.flatMap(\.assignments)
        return Double(all.filter { $0.status == status }.count) / Double(max(1, all.count))
    }

    var body: some View {
        let open: Double = share(.notStarted)
        let sent: Double = share(.submitted)
        let graded: Double = share(.graded)
        let done: Double = sent + graded
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Inlämningar").font(.app(18, .medium))
                Spacer()
                Text(done, format: .percent.precision(.fractionLength(0))).font(.app(32, .light))
            }
            GeometryReader { geo in
                let width: CGFloat = geo.size.width - 12
                HStack(spacing: 6) {
                    segment("Att göra", open, width * open, .onAccent) { Rectangle().fill(Paint.accent) }
                    segment("Skickat", sent, width * sent, .onStrong) { Rectangle().fill(Paint.strong) }
                    segment("Klart", graded, width * graded, .ink) { Hatch() }
                }
            }
        }
        .padding(.horizontal, 6)
    }

    private func segment(_ title: LocalizedStringKey, _ share: Double, _ width: CGFloat, _ text: Paint,
                         @ViewBuilder fill: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(share, format: .percent.precision(.fractionLength(0))).font(.app(11)).foregroundStyle(Paint.ink)
            Text(title).font(.app(12, .medium)).lineLimit(1)
                .foregroundStyle(text)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .background(fill())
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .frame(width: max(0, width))
    }
}

struct TodayTasksCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let today = state.tasks.filter { Swedish.calendar.isDateInToday($0.due) }.sorted { $0.due < $1.due }
        Card(dark: true, padding: 20) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Dagens uppgifter").font(.app(19, .medium))
                    Spacer()
                    Text(verbatim: "\(today.filter(\.done).count)/\(today.count)").font(.app(30, .light)).foregroundStyle(Paint.accentOnStrong)
                }
                .padding(.bottom, 8)
                ScrollView {
                    VStack(spacing: 4) {
                        if today.allSatisfy(\.done) {
                            MascotEmpty(pose: .cheering, text: "Allt klart för i dag!", size: 72, paint: .onStrong)
                        }
                        ForEach(today) { task in
                            HStack(spacing: 12) {
                                Image(systemName: task.done ? "checkmark.circle" : "circle.dashed")
                                    .frame(width: 40, height: 40)
                                    .background(Paint.onStrong.opacity(0.09), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(task.title).font(.app(13, .medium)).strikethrough(task.done).lineLimit(1)
                                    Text(verbatim: [Swedish.time(task.due), task.tag].compactMap(\.self).joined(separator: " · "))
                                        .font(.app(11)).opacity(0.5)
                                }
                                Spacer(minLength: 4)
                                CheckCircle(done: task.done, onDark: true) { state.toggleTask(task.id) }
                            }
                            .frame(height: 52)
                            .opacity(task.done ? 0.6 : 1)
                        }
                    }
                }
                Button { state.overlay = .newTask } label: {
                    Label("Lägg till uppgift", systemImage: "plus")
                        .font(.app(13, .medium))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Paint.onStrong.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct AccordionCard: View {
    private enum Section { case courses, deadlines }
    @Environment(AppState.self) private var state
    @Environment(\.motionDisabled) private var motionDisabled
    @State private var open: Section? = .deadlines

    private struct Row {
        let title: String
        let detail: String
    }

    private var upcoming: [Row] {
        var open: [(course: String, item: Assignment)] = []
        for course in state.courses {
            for item in course.assignments where item.status == .notStarted {
                open.append((course.name, item))
            }
        }
        open.sort { $0.item.due < $1.item.due }
        return open.map { entry in
            let day: String = Swedish.string(entry.item.due, .dateTime.day().month(.abbreviated))
            return Row(title: entry.item.title, detail: "\(entry.course) · \(day)")
        }
    }

    var body: some View {
        Card {
            VStack(spacing: 6) {
                header("Aktiva kurser", .courses)
                if open == .courses {
                    rows(state.courses.map { Row(title: $0.name, detail: $0.code) }, icon: "book.closed")
                }
                Divider()
                header("Kommande inlämningar", .deadlines)
                if open == .deadlines {
                    rows(upcoming, icon: "doc.text")
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func header(_ title: LocalizedStringKey, _ section: Section) -> some View {
        Button {
            withAnimation(motionDisabled ? nil : .snappy) { open = open == section ? nil : section }
        } label: {
            HStack(spacing: 10) {
                Circle().fill(open == section ? Paint.accent : .ink.opacity(0.4)).frame(width: 9, height: 9)
                Text(title).font(.app(14, .medium))
                Spacer()
                Image(systemName: open == section ? "chevron.up" : "chevron.down").font(.system(size: 11))
            }
            .frame(height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func rows(_ items: [Row], icon: String) -> some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(items.indices, id: \.self) { index in
                    HStack(spacing: 12) {
                        Image(systemName: icon)
                            .foregroundStyle(Paint.accentOnStrong)
                            .frame(width: 40, height: 40)
                            .background(Paint.strong, in: RoundedRectangle(cornerRadius: 13))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(items[index].title).font(.app(13, .medium)).lineLimit(1)
                            Text(items[index].detail).font(.app(11)).foregroundStyle(Paint.muted).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}

struct MiniWeekCard: View {
    @Environment(AppState.self) private var state
    @State private var offset = 0

    var body: some View {
        let anchor = Swedish.calendar.date(byAdding: .weekOfYear, value: offset, to: .now)!
        let week = Swedish.week(of: anchor)
        Card(padding: 20) {
            VStack(spacing: 12) {
                HStack {
                    PillButton(title: "Förra veckan") { offset -= 1 }
                    Spacer()
                    Text(verbatim: Swedish.string(week[0], .dateTime.month(.wide).year()).capitalized).font(.app(15, .medium))
                    Spacer()
                    PillButton(title: "Nästa vecka") { offset += 1 }
                }
                HStack(alignment: .top, spacing: 6) {
                    ForEach(week, id: \.self) { day in
                        VStack(spacing: 6) {
                            DayHeader(day: day)
                            ForEach(state.events(on: day).prefix(3)) { event in
                                EventBlock(event: event, compact: true).frame(height: 52)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }
}
