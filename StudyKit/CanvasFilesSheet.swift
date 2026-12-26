import SwiftUI

/// Lets the student pick which of a Canvas course's PDFs to copy into Snø.
struct CanvasFilesSheet: View {
    let courseKey: String
    let store: StudyStore

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var files: [CanvasFile]?
    @State private var chosen: Set<Int> = []
    @State private var problems: [String] = []
    @State private var fetching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Filer i Studium").font(.app(20, .medium))
            Text("Välj vad du vill spara. Utdrag ur en fil skickas till \(AIProvider.current.name) när du frågar Snø om den.")
                .font(.app(12)).foregroundStyle(.secondary)
            if let files {
                if files.isEmpty { Text("Inga PDF:er att hämta.").font(.app(13)) }
                List(files) { file in
                    Toggle(isOn: Binding(get: { chosen.contains(file.id) }, set: { on in
                        if on { chosen.insert(file.id) } else { chosen.remove(file.id) }
                    })) {
                        HStack {
                            Text(verbatim: file.name)
                            Spacer()
                            Text(Int64(file.size), format: .byteCount(style: .file)).foregroundStyle(.secondary)
                        }
                    }
                }
            } else if problems.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ForEach(problems, id: \.self) { Text(verbatim: $0).font(.app(12)).foregroundStyle(.orange) }
            Spacer(minLength: 0)
            HStack {
                Button("Stäng") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if fetching { ProgressView().controlSize(.small) }
                Button("Hämta valda") { Task { await fetch() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty || fetching)
            }
        }
        .padding(20)
        .frame(width: 560, height: 480)
        .task {
            do { files = try await state.canvasFiles(courseKey: courseKey) } catch { problems = [error.localizedDescription] }
        }
    }

    private func fetch() async {
        fetching = true
        problems = []
        for file in files ?? [] where chosen.contains(file.id) {
            do {
                let url = try await state.canvasDownload(file)
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                try await store.add(pdfAt: url, courseKey: courseKey)
                chosen.remove(file.id)
            } catch {
                problems.append("\(file.name): \(error.localizedDescription)")
            }
        }
        fetching = false
        if problems.isEmpty { dismiss() }
    }
}
