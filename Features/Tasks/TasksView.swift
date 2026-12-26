import SwiftUI

extension TaskSection {
    var title: LocalizedStringKey {
        switch self {
        case .overdue: "Försenade"
        case .today: "Idag"
        case .tomorrow: "Imorgon"
        case .later: "Senare"
        case .noDate: "Utan datum"
        }
    }
}

struct TasksView: View {
    @Environment(AppState.self) private var state
    @State private var draft = ""

    var body: some View {
        let now = Date.now
        let open = state.tasks.filter { !$0.done }.sorted(by: TaskItem.byDue)
        let today = state.tasks.filter { $0.isDue(on: now) }
        let overdue = open.filter { TaskSection.of($0.due, now: now) == .overdue }
        let week = Swedish.calendar.dateInterval(of: .weekOfYear, for: now)!
        let finished = state.tasks.filter { $0.completedAt.map(week.contains) ?? false }.count

        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Uppgifter"), subtitle: Text("Öppna: \(open.count) · Försenade: \(overdue.count)")) {
                PillButton(title: "Förslag från schemat", icon: "sparkles") { state.overlay = .suggestions }
                PillButton(title: "Från skärmbild", icon: "camera.viewfinder") { state.overlay = .taskImport }
                PillButton(title: "Ny uppgift", icon: "plus", style: .dark) { state.overlay = .newTask }
            }
            HStack(spacing: 18) {
                summary("Idag", today.filter { !$0.done }.count) {
                    ProgressView(value: Double(today.filter(\.done).count), total: Double(max(1, today.count)))
                        .tint(Paint.accentInk)
                }
                summary("Försenade", overdue.count) {
                    Text(overdue.first?.title ?? "").font(.app(12)).foregroundStyle(Paint.muted).lineLimit(1)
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
                EmblemButton(key: Emblem.ownKey, size: 34)
                TextField("Skriv till exempel: CAD ska in på torsdag", text: $draft)
                    .textFieldStyle(.plain)
                    .onSubmit(add)
                // What will be added, before it is.
                if !draft.trimmingCharacters(in: .whitespaces).isEmpty {
                    let read = TaskText.read(draft, courses: state.courses)
                    Text(verbatim: "\(read.title) · \(Swedish.string(read.due, .dateTime.weekday(.abbreviated).day().month(.abbreviated)))\(read.allDay ? "" : " \(Swedish.time(read.due))")")
                        .font(.app(11, .medium)).foregroundStyle(Paint.muted).lineLimit(1)
                }
                PillButton(title: "Lägg till", style: .dark, action: add)
            }
            .padding(.leading, 10).padding(.trailing, 8)
            .frame(height: 54)
            .frost(radius: 27, opacity: 0.45)
            .entrance(1)

            if state.tickTickConnected, let problem = state.tickTickProblem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 18, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 18) {
                ForEach(TaskSection.allCases, id: \.self) { section in
                    let items = open.filter { TaskSection.of($0.due, now: now) == section }
                    Card(padding: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(section.title).font(.app(20, .medium))
                                    .foregroundStyle(section == .overdue ? Paint.warning : .ink)
                                Text(items.count, format: .number).font(.app(11, .bold))
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(Paint.ink.opacity(0.08), in: Capsule())
                            }
                            ForEach(items) { row($0) }
                            if items.isEmpty { Text("Inget här").font(.app(12)).foregroundStyle(Paint.muted) }
                        }
                    }
                }
            }
            .entrance(2)

            // So that a task checked off by mistake can be found and opened again.
            let cleared = state.tasks.filter { $0.completedAt.map(week.contains) ?? false }
            if !cleared.isEmpty {
                Card(padding: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Klara denna vecka").font(.app(20, .medium))
                        ForEach(cleared) { row($0) }
                    }
                }
            }
        }
    }

    private func summary(_ title: LocalizedStringKey, _ count: Int, @ViewBuilder footer: () -> some View) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.app(13)).foregroundStyle(Paint.muted)
                Text(count, format: .number).font(.app(46, .light))
                footer()
            }
        }
    }

    private func row(_ task: TaskItem) -> some View {
        HStack(spacing: 12) {
            CheckCircle(done: task.done) { state.toggleTask(task.id) }
            EmblemView(badge: state.badge(for: task), size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).font(.app(13, .semibold)).lineLimit(1)
                Group {
                    if let due = task.due {
                        Text(verbatim: task.isAllDay ? Swedish.string(due, .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                             : Swedish.string(due, .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                    } else {
                        Text("Inget datum")
                    }
                }
                    .font(.app(11)).foregroundStyle(Paint.muted)
            }
            Spacer(minLength: 4)
            if let tag = task.tag {
                Text(tag).font(.app(11, .medium)).padding(.horizontal, 11).padding(.vertical, 5)
                    .background(Paint.surface.opacity(0.7), in: Capsule())
            }
            if task.important { Image(systemName: "flag.fill").foregroundStyle(Paint.warning).accessibilityLabel("Viktig") }
            if let remote = task.remote {
                if let url = URL(string: "https://ticktick.com/webapp/#p/\(remote.projectId)/tasks/\(remote.id)") {
                    Link(destination: url) { Image(systemName: "arrow.up.right.square") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Öppna i TickTick")
                        .help("Öppna i TickTick")
                }
            } else {
                Button { state.deleteTask(task.id) } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ta bort")
            }
        }
        .padding(.horizontal, 14).frame(height: 58)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 18))
    }

    private func add() {
        guard !draft.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let read = TaskText.read(draft, courses: state.courses)
        state.addTask(read.title, due: read.due, allDay: read.allDay, course: read.course)
        draft = ""
    }
}
