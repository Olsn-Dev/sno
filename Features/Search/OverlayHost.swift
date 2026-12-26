import SwiftUI

/// Dimmed layer for the search palette and the new task sheet.
struct OverlayHost: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if state.awaitingPermissions {
            // Stays until OK: a click beside it or Esc does nothing.
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(.black.opacity(0.28))
                PermissionNotice()
                    .padding(20)
                    .frame(width: 480)
                    .background(Paint.panel.opacity(0.97), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
                    .padding(.top, 140)
            }
        } else if let overlay = state.overlay {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(.black.opacity(0.28))
                    .onTapGesture { state.overlay = nil }
                Group {
                    switch overlay {
                    case .search: SearchPalette()
                    case .newTask: NewTaskSheet()
                    case .newCourse: NewCourseSheet()
                    case .clade: AssistantPanel()
                    case .tutorial: TutorialSheet()
                    case .suggestions: SuggestionsSheet()
                    case .courseImport: CourseImportSheet()
                    case .taskImport: TaskImportSheet()
                    }
                }
                .padding(20)
                .frame(width: overlay == .clade ? 680 : 560)
                .frame(maxHeight: overlay == .clade ? 640 : nil)
                .background(Paint.panel.opacity(0.97), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
                .padding(.top, overlay == .clade ? 80 : 110)
                .padding(.bottom, 20)
            }
            .onExitCommand { state.overlay = nil }
        }
    }
}

struct SearchPalette: View {
    private struct Hit: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
        let page: Page
        var course: String?
    }

    @Environment(AppState.self) private var state
    @State private var query = ""
    @FocusState private var focused: Bool

    private var hits: [Hit] {
        var all: [Hit] = state.courses.map {
            Hit(title: $0.name, detail: $0.code, page: .courses, course: $0.id)
        }
        all += state.tasks.map { Hit(title: $0.title, detail: $0.tag ?? "", page: .tasks) }
        all += state.mails.map { Hit(title: $0.subject, detail: $0.sender, page: .inbox) }
        all += state.events.map { Hit(title: $0.title, detail: $0.location, page: .calendar) }
        guard !query.isEmpty else { return Array(all.prefix(7)) }
        return Array(all.filter { "\($0.title) \($0.detail)".localizedCaseInsensitiveContains(query) }.prefix(9))
    }

    var body: some View {
        VStack(spacing: 6) {
            TextField("Sök kurser, uppgifter, mejl och händelser…", text: $query)
                .textFieldStyle(.plain)
                .font(.app(17))
                .focused($focused)
                .padding(8)
                .onSubmit { if let first = hits.first { open(first) } }
            Divider()
            ForEach(hits) { hit in
                Button { open(hit) } label: {
                    HStack {
                        Text(hit.title).font(.app(13, .medium)).lineLimit(1)
                        Spacer()
                        Text(hit.detail).font(.app(11)).foregroundStyle(Paint.muted)
                        Text(hit.page.title).font(.app(10)).padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Paint.ink.opacity(0.08), in: Capsule())
                    }
                    .frame(height: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if hits.isEmpty { MascotEmpty(pose: .worried, text: "Inga träffar", size: 80) }
        }
        .onAppear { focused = true }
    }

    private func open(_ hit: Hit) {
        if let course = hit.course { state.selectedCourse = course }
        state.page = hit.page
        state.overlay = nil
    }
}

struct NewTaskSheet: View {
    @Environment(AppState.self) private var state
    @State private var title = ""
    @State private var due = Date.now
    @State private var course: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ny uppgift").font(.app(20, .medium))
            TextField("Vad ska göras?", text: $title)
                .snoField()
                .focused($focused)
                .onSubmit(save)
            DateField(label: "Senast", date: $due, withTime: true)
            if !state.courses.isEmpty {
                Picker("Kurs", selection: $course) {
                    Text("Ingen").tag(String?.none)
                    ForEach(state.courses) { Text(verbatim: $0.name).tag(Optional($0.id)) }
                }
                .fixedSize()
            }
            HStack {
                Spacer()
                PillButton(title: "Avbryt") { state.overlay = nil }
                PillButton(title: "Spara", style: .dark, action: save)
            }
        }
        .onAppear { focused = true }
    }

    private func save() {
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        state.addTask(title, due: due, allDay: false, course: course)
        state.overlay = nil
    }
}

struct NewCourseSheet: View {
    @Environment(AppState.self) private var state
    @State private var name = ""
    @State private var code = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ny kurs").font(.app(20, .medium))
            TextField("Kursens namn", text: $name)
                .snoField()
                .focused($focused)
                .onSubmit(save)
            TextField("Kurskod (valfri)", text: $code)
                .snoField()
                .onSubmit(save)
            HStack {
                Spacer()
                PillButton(title: "Avbryt") { state.overlay = nil }
                PillButton(title: "Spara", style: .dark, action: save)
            }
        }
        .onAppear { focused = true }
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        state.addCourse(name: name, code: code)
        state.page = .courses
        state.overlay = nil
    }
}
