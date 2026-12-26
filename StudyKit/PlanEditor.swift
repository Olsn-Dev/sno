import SwiftUI

/// Where the student says what to change. Nothing is saved before the changed days are approved.
struct PlanEditor: View {
    let courseKey: String
    let store: StudyStore
    let exam: Date
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var wish = ""
    @State private var proposal: PlanAdjustments?
    @State private var unread: [String] = []
    @State private var note: String?

    var body: some View {
        let study = store.study(courseKey)
        Inset {
            Text("Ändra planen med Snø").font(.app(14, .semibold))
            HStack(spacing: 10) {
                TextField("Till exempel: inget plugg på fredagar, flytta tisdag till torsdag", text: $wish)
                    .snoField()
                    .onSubmit(read)
                PillButton(title: "Ändra", style: .dark, action: read)
                    .disabled(wish.trimmingCharacters(in: .whitespaces).isEmpty || store.isBusy(courseKey, "planchange"))
            }
            if store.isBusy(courseKey, "planchange") {
                ThinkingSnow()
            } else if let problem = store.problem(courseKey, "planchange") {
                Label(problem, systemImage: "exclamationmark.triangle").font(.app(12)).foregroundStyle(Paint.warning)
            }
            if !unread.isEmpty {
                Text("Jag förstod inte: \(unread.joined(separator: ", "))").font(.app(12)).foregroundStyle(Paint.warning)
                PillButton(title: "Fråga \(AIProvider.current.name) (drar av din gräns)", icon: "paperplane", action: askClaude)
                    .disabled(store.isBusy(courseKey, "planchange"))
            }
            if let note { Text(verbatim: note).font(.app(12)).foregroundStyle(Paint.muted) }
            if let proposal { preview(proposal) }
            if proposal == nil, !study.planUndo.isEmpty {
                HStack {
                    PillButton(title: "Ångra senaste", icon: "arrow.uturn.backward") { store.undoPlan(courseKey) }
                    PillButton(title: "Återställ planen") { store.resetPlan(courseKey) }
                }
            }
        }
    }

    @ViewBuilder private func preview(_ proposal: PlanAdjustments) -> some View {
        let before = store.plan(for: courseKey, exam: exam)
        let after = store.plan(for: courseKey, exam: exam, adjustments: proposal)
        let old = Dictionary(uniqueKeysWithValues: before.map { ($0.date, $0) })
        let changed = after.filter { old[$0.date] != $0 }
        Text("Det här ändras").font(.app(13, .semibold))
        if changed.isEmpty { Text("Inga dagar ser annorlunda ut.").font(.app(12)) }
        ForEach(changed.prefix(8)) { day in
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: Swedish.string(day.date, .dateTime.weekday(.wide).day().month())).font(.app(12, .semibold))
                if let was = old[day.date] {
                    Text(verbatim: was.summary).font(.app(11)).strikethrough().foregroundStyle(Paint.muted)
                }
                Text(verbatim: day.summary).font(.app(12))
            }
        }
        if changed.count > 8 { Text("och \(changed.count - 8) dagar till").font(.app(11)).foregroundStyle(Paint.muted) }
        HStack {
            PillButton(title: "Godkänn", icon: "checkmark", style: .dark) {
                store.changePlan(courseKey, to: proposal)
                clear()
                wish = ""
            }
            PillButton(title: "Avbryt") { clear() }
        }
    }

    private func clear() {
        proposal = nil
        unread = []
        note = nil
    }

    private func read() {
        let text = wish.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        clear()
        let reading = PlanText.read(text, topics: store.topicNames(for: courseKey))
        unread = reading.unknown
        if !reading.commands.isEmpty { propose(reading.commands) }
    }

    private func propose(_ commands: [PlanCommand]) {
        proposal = store.study(courseKey).plan.applying(commands, now: .now) {
            store.plan(for: courseKey, exam: exam, adjustments: $0)
        }
        if proposal == nil { note = String(localized: "Det gav ingen ändring. Kontrollera att det finns ett pass den dagen.") }
    }

    private func askClaude() {
        let text = wish
        clear()
        let model = ClaudeModel.forTask(.assistant, preferred: preferred)
        Task {
            if let commands = await store.planCommands(courseKey: courseKey, wish: text, exam: exam, model: model) {
                if commands.isEmpty {
                    note = String(localized: "Det går inte att göra med planen.")
                } else {
                    propose(commands)
                }
            }
        }
    }
}

extension PlanDay {
    var summary: String {
        if isRehearsal { return String(localized: "Genrep: gör en övningstenta på tid") }
        if isRest { return String(localized: "Ledigt") }
        if topics.isEmpty { return String(localized: "Inget pass") }
        // Two passes of the same topic are written once, with their number.
        var names: [String] = []
        for topic in topics where !names.contains(topic) { names.append(topic) }
        return names.map { name in
            let count = topics.count { $0 == name }
            return count > 1 ? "\(name) × \(count)" : name
        }.joined(separator: " · ")
    }
}
