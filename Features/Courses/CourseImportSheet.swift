import SwiftUI

struct CourseImportSheet: View {
    @Environment(AppState.self) private var state
    @State private var found: [CourseScan.Found]?
    @State private var picked: Set<String> = []
    @State private var reading = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Kurser från skärmbild").font(.app(20, .medium))
            Text("Ta en bild av kurslistan i Canvas (⌘⌃⇧4 lägger den i urklipp) och klistra in den här. Bilden läses på datorn och sparas inte.")
                .font(.app(12)).foregroundStyle(Paint.muted)
            ImagePickRow(reading: reading, read: read)
            if let found {
                ForEach(found) { row($0) }
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
            }
            HStack {
                Spacer()
                PillButton(title: "Stäng") { state.overlay = nil }
                if !picked.isEmpty {
                    PillButton(title: "Lägg till valda", style: .dark, action: add)
                }
            }
        }
        .imageDrop(read)
    }

    private func exists(_ course: CourseScan.Found) -> Bool {
        state.courses.contains { $0.code.caseInsensitiveCompare(course.code) == .orderedSame }
    }

    private func row(_ course: CourseScan.Found) -> some View {
        let added = exists(course)
        let selected = picked.contains(course.id)
        return Button { picked.formSymmetricDifference([course.id]) } label: {
            HStack(spacing: 10) {
                Image(systemName: selected || added ? "checkmark.circle.fill" : "circle").font(.system(size: 18))
                EmblemView(badge: .automatic(for: course.name), size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: course.name).font(.app(13, .semibold)).lineLimit(1)
                    Text(verbatim: added ? "\(course.code) · \(String(localized: "finns redan"))" : course.code)
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 52)
            .background(Paint.inset, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(added)
        .opacity(added ? 0.55 : 1)
    }

    private func read(_ data: Data?) {
        guard let data else {
            problem = String(localized: "Det finns ingen bild att läsa.")
            return
        }
        problem = nil
        reading = true
        Task {
            let courses = CourseScan.courses(in: (try? await CourseScan.lines(in: data)) ?? [])
            reading = false
            found = courses
            picked = Set(courses.filter { !exists($0) }.map(\.id))
            if courses.isEmpty { problem = String(localized: "Jag hittade inga kurskoder i bilden.") }
        }
    }

    private func add() {
        for course in found ?? [] where picked.contains(course.id) && !exists(course) {
            state.addCourse(name: course.name, code: course.code)
        }
        state.page = .courses
        state.overlay = nil
    }
}
