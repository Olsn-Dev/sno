import SwiftUI

struct SuggestionsSheet: View {
    @Environment(AppState.self) private var state
    @State private var suggestions: [TaskSuggestion]?
    @State private var picked: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Förslag från schemat").font(.app(20, .medium))
            Text(state.tickTickConnected && state.tickTickList != nil
                 ? "Välj det du vill ha. Det du lägger till hamnar även i TickTick."
                 : "Välj det du vill ha. Ingenting läggs till av sig självt.")
                .font(.app(12)).foregroundStyle(Paint.muted)
            if let suggestions {
                if suggestions.isEmpty {
                    MascotEmpty(pose: .calm, text: hasSchedule ? "Inget nytt att förbereda i schemat just nu."
                                : "Markera vilken kalender som är ditt schema under Inställningar, Integrationer.", size: 80)
                        .frame(maxWidth: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 6) { ForEach(suggestions) { row($0) } }
                    }
                    .frame(height: min(360, CGFloat(suggestions.count) * 58))
                }
            } else {
                MascotEmpty(pose: .thinking, text: "Tittar i schemat …", size: 80).frame(maxWidth: .infinity)
            }
            HStack {
                Spacer()
                PillButton(title: "Stäng") { state.overlay = nil }
                if !picked.isEmpty {
                    PillButton(title: "Lägg till valda", style: .dark, action: add)
                }
            }
        }
        .task { suggestions = await state.suggestedTasks() }
    }

    private var hasSchedule: Bool { state.calendars.contains { state.role(of: $0) == .schedule } }

    private func row(_ suggestion: TaskSuggestion) -> some View {
        let selected = picked.contains(suggestion.id)
        return Button { picked.formSymmetricDifference([suggestion.id]) } label: {
            HStack(spacing: 10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 18))
                EmblemView(badge: state.badge(for: TaskItem(title: suggestion.title, course: suggestion.course)), size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: suggestion.title).font(.app(13, .semibold)).lineLimit(1)
                    Text("Klart \(Swedish.string(suggestion.due, .dateTime.weekday(.abbreviated).day().month(.abbreviated))) · passet \(Swedish.string(suggestion.lesson, .dateTime.weekday(.abbreviated).hour().minute()))")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 52)
            .background(Paint.inset, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func add() {
        for suggestion in suggestions ?? [] where picked.contains(suggestion.id) {
            state.addTask(suggestion.title, due: suggestion.due, course: suggestion.course)
        }
        state.overlay = nil
    }
}
