import SwiftUI

struct TaskImportSheet: View {
    private struct Proposal: Identifiable {
        let id = UUID()
        var title: String
        var due: Date
        var allDay: Bool
        var picked = true
    }

    @Environment(AppState.self) private var state
    @State private var proposals: [Proposal] = []
    @State private var course: String?
    @State private var reading = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Uppgifter från skärmbild").font(.app(20, .medium))
            Text("Ta en bild av listan med uppgifter och datum (⌘⌃⇧4) och klistra in den. Kontrollera titlar och datum innan du lägger till.")
                .font(.app(12)).foregroundStyle(Paint.muted)
            PillPicker(title: "Kurs", selection: $course, options: [String?.none] + state.courses.map { $0.id }, name: { id in
                state.courses.first { $0.id == id }?.name ?? String(localized: "Ingen")
            })
            ImagePickRow(reading: reading, read: read)
            if !proposals.isEmpty {
                ScrollView {
                    VStack(spacing: 8) { ForEach($proposals) { row($0) } }
                }
                .frame(height: min(300, CGFloat(proposals.count) * 100))
                if state.tickTickConnected, let list = state.tickTickLists.first(where: { $0.id == state.tickTickList }) {
                    Text("Läggs även i TickTick-listan \(list.name).").font(.app(11)).foregroundStyle(Paint.warning)
                }
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
            }
            HStack {
                Spacer()
                PillButton(title: "Stäng") { state.overlay = nil }
                if proposals.contains(where: \.picked) {
                    PillButton(title: "Lägg till valda", style: .dark, action: add)
                }
            }
        }
        .imageDrop(read)
        .onAppear { course = state.courses.first { $0.id == state.selectedCourse }?.id }
    }

    private func row(_ proposal: Binding<Proposal>) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { proposal.wrappedValue.picked.toggle() } label: {
                Image(systemName: proposal.wrappedValue.picked ? "checkmark.circle.fill" : "circle").font(.system(size: 18))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ta med")
            VStack(alignment: .leading, spacing: 6) {
                TextField("Titel", text: proposal.title).snoField()
                DateField(label: "Senast", date: proposal.due, withTime: !proposal.wrappedValue.allDay)
            }
        }
    }

    private func read(_ data: Data?) {
        guard let data else {
            problem = String(localized: "Det finns ingen bild att läsa.")
            return
        }
        problem = nil
        reading = true
        Task {
            let found = TaskScan.tasks(in: (try? await CourseScan.lines(in: data)) ?? [])
            reading = false
            proposals = found.map { Proposal(title: $0.title, due: $0.due, allDay: $0.allDay) }
            if found.isEmpty { problem = String(localized: "Jag hittade inga uppgifter med datum i bilden.") }
        }
    }

    private func add() {
        for proposal in proposals where proposal.picked {
            state.addTask(proposal.title, due: proposal.due, allDay: proposal.allDay, course: course)
        }
        state.overlay = nil
    }
}
