import SwiftUI

extension StudentFact.Topic {
    var title: LocalizedStringKey {
        switch self {
        case .learning: "Hur du lär dig bäst"
        case .trouble: "Det du brukar fastna på"
        case .strength: "Det du redan kan"
        case .goal: "Mål"
        case .studies: "Dina studier"
        case .habits: "Tider och vanor"
        case .wishes: "Hur du vill ha det"
        }
    }

    var icon: String {
        switch self {
        case .learning: "lightbulb"
        case .trouble: "exclamationmark.triangle"
        case .strength: "checkmark.circle"
        case .goal: "flag"
        case .studies: "graduationcap"
        case .habits: "clock"
        case .wishes: "slider.horizontal.3"
        }
    }

    /// To start from while the list is empty.
    static var starters: [(topic: StudentFact.Topic, text: String)] {
        [(.learning, String(localized: "Vill ha räkneexempel före teori")),
         (.learning, String(localized: "Vill förstå teorin före räkneexemplen")),
         (.learning, String(localized: "Förstår lättare med en figur")),
         (.wishes, String(localized: "Vill ha korta svar")),
         (.wishes, String(localized: "Vill ha utförliga förklaringar")),
         (.habits, String(localized: "Pluggar helst på förmiddagen")),
         (.habits, String(localized: "Pluggar helst på kvällen"))]
    }
}

extension MemoryChange {
    /// What happened, in a line.
    var line: String {
        switch kind {
        case .added: String(localized: "Snø minns: \(fact.text)")
        case .changed: String(localized: "Snø ändrade: \(fact.text)")
        case .forgotten: String(localized: "Snø glömde: \(fact.text)")
        }
    }
}

/// Under an answer: what Snø wrote down, which can be taken back at once.
struct MemoryLines: View {
    let turn: ChatTurn
    let chat: String
    let store: StudyStore
    @AppStorage(StudentMemory.key) private var consent = ""
    @Environment(AppState.self) private var state

    var body: some View {
        ForEach(turn.memory) { change in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "brain").foregroundStyle(Paint.muted).accessibilityHidden(true)
                Text(verbatim: change.line).strikethrough(change.undone == true).foregroundStyle(Paint.muted)
                if change.undone == true {
                    Text("Ångrat").foregroundStyle(Paint.muted)
                } else {
                    TextButton(title: "Ångra") { store.undoMemory(change, in: chat) }
                }
            }
            .font(.app(12))
        }
        // The student asks for it, but has not let Snø remember anything.
        if turn.memory.isEmpty, turn.answer != nil, consent != state.aiProvider.rawValue,
           StudentMemory.asksToRemember(turn.question) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "brain").foregroundStyle(Paint.muted).accessibilityHidden(true)
                Text("Snø sparar inget om dig just nu.").foregroundStyle(Paint.muted)
                TextButton(title: "Visa inställningen") { state.page = .profile }
            }
            .font(.app(12))
        }
    }
}

/// A word to click in running text, with room around it.
private struct TextButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.app(12, .semibold)).underline()
                .padding(.horizontal, 6).padding(.vertical, 5).contentShape(Rectangle())
                .padding(.horizontal, -6).padding(.vertical, -5)
        }
        .buttonStyle(.plain)
    }
}

/// The switch, the same in the settings and in the profile.
struct StudentMemorySwitch: View {
    @AppStorage(StudentMemory.key) private var consent = ""
    @Environment(AppState.self) private var state

    var body: some View {
        SettingSwitch(title: "Lär känna mig", isOn: Binding(
            get: { consent == state.aiProvider.rawValue },
            set: { consent = $0 ? state.aiProvider.rawValue : "" }))
    }
}

/// Everything Snø knows about the student, to read, change and take away.
struct StudentMemoryCard: View {
    let store: StudyStore
    @Environment(AppState.self) private var state
    @AppStorage(StudentMemory.key) private var consent = ""
    @State private var writing = false
    @State private var text = ""
    @State private var topic = StudentFact.Topic.learning
    @State private var editing: UUID?
    @State private var clearing = false
    /// The list before something was taken away, and after, so that it is only put back while nothing else has changed.
    @State private var removed: (before: StudentMemory, after: StudentMemory)?
    @FocusState private var focused: Bool

    private var isOn: Bool { consent == state.aiProvider.rawValue }
    private var memory: StudentMemory { store.student }
    private var isFull: Bool { memory.facts.count >= StudentMemory.limit }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                header
                if !isOn {
                    Text(memory.isEmpty
                         ? "Snø kan lära känna dig medan ni pluggar: hur du lär dig bäst, vad du brukar fastna på och vad du siktar mot. Då slipper du förklara det igen i varje chatt."
                         : "Minnet är av. Listan ligger kvar men används inte.")
                        .font(.app(13))
                } else if memory.facts.isEmpty, !writing {
                    starters
                }
                if writing { writer }
                if !memory.facts.isEmpty { facts.opacity(isOn ? 1 : 0.6) }
                if !memory.unsure.isEmpty { unsure }
                if let removed, removed.after == memory {
                    HStack(spacing: 10) {
                        Text("Borttaget. Snø skriver inte upp det igen.").font(.app(12)).foregroundStyle(Paint.muted)
                        PillButton(title: "Ångra", icon: "arrow.uturn.backward") {
                            store.changeStudent { $0 = removed.before }
                            self.removed = nil
                        }
                    }
                }
                Text("Snø fyller på listan medan ni pratar och visar det under svaret. Listan, klarade nivåer och det som gick sämst i kursen skickas till \(state.aiProvider.name) med dina frågor, aldrig till webbsökningen. Prov och rättning får inte se den. Byter du AI stängs minnet av.")
                    .font(.app(11)).foregroundStyle(Paint.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .confirmationDialog("Rensa allt Snø vet om dig?", isPresented: $clearing) {
            Button("Rensa allt", role: .destructive) {
                store.changeStudent { $0 = StudentMemory() }
                removed = nil
            }
        } message: {
            Text("Det går inte att ångra. Kurser, resultat och chattar ligger kvar.")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Det Snø vet om dig").font(.app(20, .medium))
            if !memory.facts.isEmpty {
                Text("\(memory.facts.count) av \(StudentMemory.limit)").font(.app(12)).foregroundStyle(Paint.muted)
            }
            Spacer(minLength: 8)
            if isOn, !writing {
                PillButton(title: "Lägg till", icon: "plus") {
                    writing = true
                    focused = true
                }
                .disabled(isFull)
                .help(isFull ? "Listan är full. Ta bort något först." : "Skriv något Snø ska veta")
            }
            if !memory.isEmpty { PillButton(title: "Rensa allt", icon: "trash") { clearing = true } }
            HStack(spacing: 8) {
                Text("Lär känna mig").font(.app(12, .semibold)).accessibilityHidden(true)
                StudentMemorySwitch()
            }
            .fixedSize()
        }
    }

    private var starters: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Listan är tom. Börja med något som stämmer, eller prata med Snø som vanligt.").font(.app(13))
            FlowRow(spacing: 8) {
                ForEach(StudentFact.Topic.starters, id: \.text) { starter in
                    PillButton(title: LocalizedStringKey(starter.text), icon: "plus") {
                        store.changeStudent { _ = $0.write(starter.text, topic: starter.topic) }
                    }
                }
            }
        }
    }

    private var writer: some View {
        HStack(spacing: 10) {
            PillPicker(title: "Om", selection: $topic, options: StudentFact.Topic.allCases, name: { $0.name })
            TextField("Till exempel: vill ha räkneexempel före teori", text: $text)
                .font(.app(13)).snoField().focused($focused).onSubmit(save)
            PillButton(title: "Spara", icon: "checkmark", style: .dark, action: save)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            PillButton(title: "Avbryt") { close() }
        }
        .onExitCommand(perform: close)
    }

    private func save() {
        guard store.changeStudent({ $0.write(text, topic: topic) }) else { return }
        close()
    }

    private func close() {
        writing = false
        text = ""
    }

    private var facts: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 3), spacing: 14) {
            ForEach(StudentFact.Topic.allCases.filter { topic in memory.facts.contains { $0.topic == topic } }) { topic in
                VStack(alignment: .leading, spacing: 3) {
                    Label(topic.title, systemImage: topic.icon).font(.app(12, .semibold)).foregroundStyle(Paint.muted)
                    ForEach(memory.facts.filter { $0.topic == topic }) { fact in
                        FactRow(fact: fact, course: courseName(fact), editing: $editing) { new in
                            store.changeStudent { $0.rewrite(fact.id, to: new) }
                        } remove: {
                            remove(fact.id)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                .background(Paint.inset, in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }

    private var unsure: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Snø har märkt det här men är inte säker. Det används inte förrän det har visat sig flera gånger.")
                .font(.app(12)).foregroundStyle(Paint.muted)
            ForEach(memory.unsure) { fact in
                HStack(spacing: 10) {
                    Image(systemName: fact.topic.icon).foregroundStyle(Paint.muted).accessibilityHidden(true)
                    Text(verbatim: fact.text).font(.app(13, .medium))
                    Spacer(minLength: 8)
                    PillButton(title: "Stämmer", icon: "checkmark") { store.changeStudent { $0.confirm(fact.id) } }
                        .disabled(isFull)
                    PillButton(title: "Stämmer inte", icon: "xmark") { remove(fact.id) }
                }
            }
        }
        .opacity(isOn ? 1 : 0.6)
    }

    private func remove(_ id: UUID) {
        let before = memory
        store.changeStudent { $0.remove(id) }
        removed = (before, memory)
    }

    private func courseName(_ fact: StudentFact) -> String? {
        fact.course.flatMap { key in state.courses.first { $0.id == key }?.name }
    }
}

extension StudentFact.Topic {
    /// The title as text, for the list to pick from.
    var name: String {
        switch self {
        case .learning: String(localized: "Hur du lär dig bäst")
        case .trouble: String(localized: "Det du brukar fastna på")
        case .strength: String(localized: "Det du redan kan")
        case .goal: String(localized: "Mål")
        case .studies: String(localized: "Dina studier")
        case .habits: String(localized: "Tider och vanor")
        case .wishes: String(localized: "Hur du vill ha det")
        }
    }
}

/// One line of the list. A click opens it for writing.
private struct FactRow: View {
    let fact: StudentFact
    let course: String?
    @Binding var editing: UUID?
    let rewrite: (String) -> Void
    let remove: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        if editing == fact.id {
            TextField("Ändra", text: $text, axis: .vertical)
                .font(.app(13)).snoField(radius: 12).focused($focused)
                .onSubmit(done)
                .onExitCommand { editing = nil }
                .onAppear {
                    text = fact.text
                    focused = true
                }
                .onChange(of: focused) { if !focused, editing == fact.id { done() } }
        } else {
            HStack(alignment: .top, spacing: 8) {
                Button { editing = fact.id } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: fact.text).font(.app(13, .medium)).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if course != nil || fact.until != nil {
                            Text(verbatim: [course, fact.until.map {
                                String(localized: "till \(Swedish.string($0, .dateTime.day().month(.abbreviated)))")
                            }].compactMap(\.self).joined(separator: " · "))
                                .font(.app(11)).foregroundStyle(Paint.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(origin)
                .accessibilityHint(Text("Ändra"))
                Button(action: remove) {
                    Image(systemName: "xmark").font(.icon(11, .semibold)).foregroundStyle(Paint.muted)
                        .frame(width: 28, height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Ta bort")
                .accessibilityLabel("Ta bort \(fact.text)")
            }
        }
    }

    private var origin: Text {
        let day = Swedish.string(fact.added, .dateTime.day().month(.wide))
        return fact.byStudent ? Text("Du skrev eller bekräftade det här. Klicka för att ändra.")
            : Text("Snø skrev det här \(day). Klicka för att ändra.")
    }

    private func done() {
        rewrite(text)
        editing = nil
    }
}

/// Buttons side by side, going on to a new line when one is full.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    private func places(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + line))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        places(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, places(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }
}
