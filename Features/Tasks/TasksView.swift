import SwiftUI

extension TaskSection {
    var title: LocalizedStringKey {
        switch self {
        case .overdue: "Försenade"
        case .today: "Idag"
        case .tomorrow: "Imorgon"
        case .later: "Senare"
        }
    }
}

struct TasksView: View {
    @Environment(AppState.self) private var state
    @Environment(\.accent) private var accent
    @State private var draft = ""

    var body: some View {
        let now = Date.now
        let open = state.tasks.filter { !$0.done }.sorted { $0.due < $1.due }
        let today = state.tasks.filter { Swedish.calendar.isDateInToday($0.due) }
        let overdue = open.filter { TaskSection.of($0.due, now: now) == .overdue }
        let week = Swedish.calendar.dateInterval(of: .weekOfYear, for: now)!
        let finished = state.tasks.filter { $0.completedAt.map(week.contains) ?? false }.count

        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Uppgifter"), subtitle: Text("Öppna: \(open.count) · Försenade: \(overdue.count)")) {
                PillButton(title: "Ny uppgift", icon: "plus", style: .dark) { state.overlay = .newTask }
            }
            HStack(spacing: 18) {
                summary("Idag", today.filter { !$0.done }.count) {
                    ProgressView(value: Double(today.filter(\.done).count), total: Double(max(1, today.count)))
                        .tint(accent)
                }
                summary("Försenade", overdue.count) {
                    Text(overdue.first?.title ?? "").font(.app(12)).foregroundStyle(Color.muted).lineLimit(1)
                }
                Card(dark: true) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Klara denna vecka").font(.app(13))
                        Text(finished, format: .number).font(.app(46, .light))
                        Text("Bockar du av här uppdateras även dashboarden.").font(.app(12)).opacity(0.6)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .entrance(0)

            HStack {
                Image(systemName: "plus")
                TextField("Lägg till en uppgift för idag och tryck Retur…", text: $draft)
                    .textFieldStyle(.plain)
                    .onSubmit(add)
                PillButton(title: "Lägg till", style: .dark, action: add)
            }
            .padding(.leading, 22).padding(.trailing, 8)
            .frame(height: 54)
            .frost(radius: 27, opacity: 0.45)
            .entrance(1)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 18, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 18) {
                ForEach(TaskSection.allCases, id: \.self) { section in
                    let items = open.filter { TaskSection.of($0.due, now: now) == section }
                    Card(padding: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(section.title).font(.app(20, .medium))
                                    .foregroundStyle(section == .overdue ? Color(hex: 0x8A5200) : .ink)
                                Text(items.count, format: .number).font(.app(11, .bold))
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(Color.ink.opacity(0.08), in: Capsule())
                            }
                            ForEach(items) { row($0) }
                            if items.isEmpty { Text("Inget här").font(.app(12)).foregroundStyle(Color.muted) }
                        }
                    }
                }
            }
            .entrance(2)
        }
    }

    private func summary(_ title: LocalizedStringKey, _ count: Int, @ViewBuilder footer: () -> some View) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.app(13)).foregroundStyle(Color.muted)
                Text(count, format: .number).font(.app(46, .light))
                footer()
            }
        }
    }

    private func row(_ task: TaskItem) -> some View {
        HStack(spacing: 12) {
            CheckCircle(done: task.done) { state.toggleTask(task.id) }
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).font(.app(13, .semibold)).lineLimit(1)
                Text(verbatim: Swedish.string(task.due, .dateTime.weekday(.abbreviated).hour().minute()))
                    .font(.app(11)).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 4)
            if let tag = task.tag {
                Text(tag).font(.app(11, .medium)).padding(.horizontal, 11).padding(.vertical, 5)
                    .background(.white.opacity(0.7), in: Capsule())
            }
            if task.important { Image(systemName: "flag.fill").foregroundStyle(Color(hex: 0xB77908)).accessibilityLabel("Viktig") }
            Button { state.tasks.removeAll { $0.id == task.id } } label: { Image(systemName: "trash") }
                .buttonStyle(.plain)
                .accessibilityLabel("Ta bort")
        }
        .padding(.horizontal, 14).frame(height: 58)
        .background(.white.opacity(0.36), in: RoundedRectangle(cornerRadius: 18))
    }

    private func add() {
        state.addTask(draft)
        draft = ""
    }
}
