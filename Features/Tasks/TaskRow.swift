import SwiftUI

/// One task, as shown on the task page and in its course. A right click moves it to a course.
struct TaskRow: View {
    let task: TaskItem
    @Environment(AppState.self) private var state

    var body: some View {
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
        .contentShape(Rectangle())
        .contextMenu {
            Picker("Kurs", selection: Binding(get: { task.course }, set: { state.setCourse($0, of: task.id) })) {
                Text("Ingen").tag(String?.none)
                ForEach(state.courses) { Text(verbatim: $0.name).tag(Optional($0.id)) }
            }
        }
    }
}
