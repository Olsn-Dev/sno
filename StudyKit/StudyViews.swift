import SwiftUI

struct OralView: View {
    let courseKey: String
    let store: StudyStore
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var topic = ""
    @State private var answer = ""

    private var model: ClaudeModel { .forTask(.oral, preferred: preferred) }

    var body: some View {
        let session = store.study(courseKey).oral
        VStack(alignment: .leading, spacing: 10) {
            TopicField(topic: $topic, topics: store.topicNames(for: courseKey))
            HStack(spacing: 12) {
                PillButton(title: "Starta förhör", icon: "play", style: .dark) {
                    let chosen = topic.trimmingCharacters(in: .whitespaces)
                    guard !chosen.isEmpty else { return }
                    Task { await store.startOral(courseKey: courseKey, topic: chosen, model: model) }
                }
                .disabled(store.isBusy(courseKey, "oral"))
                RequestStatus(store: store, courseKey: courseKey, feature: "oral")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let session {
                        Text(verbatim: session.topic).font(.app(13, .semibold))
                        ForEach(Array(session.turns.enumerated()), id: \.offset) { index, turn in
                            Inset {
                                Text("Fråga \(index + 1) av \(OralSession.questionLimit)").font(.app(11, .bold))
                                AnswerText(text: turn.question)
                                if let given = turn.answer, turn.verdict != nil {
                                    Text(verbatim: given).font(.app(12)).foregroundStyle(Paint.muted)
                                    Text(verbatim: turn.verdictLabel).font(.app(12, .bold))
                                    AnswerText(text: turn.feedback ?? "", size: 12)
                                }
                            }
                        }
                        if session.isOver {
                            Text("Förhöret är klart.").font(.app(13, .medium))
                        } else {
                            TextField("Ditt svar …", text: $answer, axis: .vertical)
                                .snoField().lineLimit(2...6)
                            PillButton(title: "Svara", icon: "paperplane", style: .dark, action: reply)
                                .disabled(store.isBusy(courseKey, "oral"))
                        }
                    } else {
                        MascotEmpty(pose: .waving, text: "Välj ett område, så ställer Snø en fråga i taget.", size: 100)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func reply() {
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task {
            await store.answerOral(courseKey: courseKey, answer: text, model: model)
            if store.problem(courseKey, "oral") == nil { answer = "" }
        }
    }
}

/// A free text topic with the course's known topics to pick from.
private struct TopicField: View {
    @Binding var topic: String
    let topics: [String]

    var body: some View {
        HStack {
            TextField("Område", text: $topic).snoField().frame(maxWidth: 360)
            if !topics.isEmpty {
                Menu("Välj") {
                    ForEach(topics, id: \.self) { name in Button(name) { topic = name } }
                }
                .fixedSize()
            }
        }
    }
}

struct CardsView: View {
    let courseKey: String
    let store: StudyStore
    /// Only cards on these topics, during and after a study sitting. All of them when empty.
    var only: [String] = []
    var startTopic = ""
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var topic = ""
    @State private var shown: UUID?
    @State private var source: Citation?

    var body: some View {
        let study = store.study(courseKey)
        let wanted = Set(only.map { $0.lowercased() })
        let cards = study.cards.filter { wanted.isEmpty || wanted.contains($0.topic.lowercased()) }
        let due = study.dueCards().filter { wanted.isEmpty || wanted.contains($0.topic.lowercased()) }
        VStack(alignment: .leading, spacing: 10) {
            TopicField(topic: $topic, topics: store.topicNames(for: courseKey))
            HStack(spacing: 12) {
                PillButton(title: "Skapa kort", icon: "sparkles", style: .dark) {
                    let model = ClaudeModel.forTask(.flashcards, preferred: preferred)
                    Task { await store.makeCards(courseKey: courseKey, topic: topic.trimmingCharacters(in: .whitespaces), model: model) }
                }
                .disabled(store.isBusy(courseKey, "cards"))
                RequestStatus(store: store, courseKey: courseKey, feature: "cards")
            }
            Text("Kort totalt: \(cards.count), att repetera nu: \(due.count)").font(.app(12)).foregroundStyle(Paint.muted)
            CoverageText(coverage: study.cardsCoverage)
            if let card = due.first {
                Inset {
                    Text(verbatim: card.topic).font(.app(11, .bold))
                    AnswerText(text: card.front, size: 16)
                    if shown == card.id {
                        Divider()
                        AnswerText(text: card.back, size: 14)
                        PillButton(title: "Visa källan", icon: "quote.opening") {
                            let title = store.documents(for: courseKey).first { $0.id == card.documentID }?.title ?? ""
                            source = Citation(documentID: card.documentID, title: title, page: card.page, quote: card.quote)
                        }
                        HStack(spacing: 10) {
                            ForEach(Flashcard.Grade.allCases, id: \.self) { grade in
                                PillButton(title: label(grade), style: grade == .good ? .dark : .light) {
                                    shown = nil
                                    store.review(courseKey: courseKey, card: card.id, grade)
                                }
                            }
                        }
                    } else {
                        PillButton(title: "Visa svaret", style: .dark) { shown = card.id }
                    }
                }
            } else {
                MascotEmpty(pose: cards.isEmpty ? .reading : .cheering,
                            text: cards.isEmpty ? "Inga kort än." : "Allt är repeterat för nu.", size: 100)
            }
        }
        .sheet(item: $source) { SourceSheet(citation: $0, file: store.file(for: $0.documentID)) }
        .onAppear { if topic.isEmpty { topic = startTopic } }
    }

    private func label(_ grade: Flashcard.Grade) -> LocalizedStringKey {
        switch grade {
        case .again: "Kunde inte"
        case .hard: "Svårt"
        case .good: "Kunde"
        }
    }
}

private struct CoverageText: View {
    let coverage: CourseStudy.Coverage?

    var body: some View {
        if let coverage, coverage.sent < coverage.total {
            Text("Bygger på \(coverage.sent) av \(coverage.total) sidor.").font(.app(11)).foregroundStyle(Paint.warning)
        }
    }
}

struct PlanView: View {
    let courseKey: String
    let store: StudyStore
    @Environment(AppState.self) private var state
    @State private var searched: String?

    var body: some View {
        let study = store.study(courseKey)
        let topics = store.topicNames(for: courseKey)
        let found = state.scheduledExam(for: courseKey)
        let exam = state.examDate(for: courseKey, chosen: study.examDate)
        FocusTimeLine(course: courseKey)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                DateField(label: "Tentadatum", date: Binding(
                    get: { exam ?? .now },
                    set: { date in store.update(courseKey) { $0.examDate = date } }))
                Stepper("Minuter per dag: \(study.minutesPerDay)", value: Binding(
                    get: { study.minutesPerDay },
                    set: { minutes in store.update(courseKey) { $0.minutesPerDay = minutes } }), in: 45...360, step: 45)
                    .fixedSize()
            }
            .font(.app(12))
            HStack(spacing: 10) {
                PillButton(title: "Hitta automatiskt", icon: "calendar.badge.checkmark") {
                    searched = courseKey
                    if let found { store.update(courseKey) { $0.examDate = found.start } }
                }
                if let found {
                    Text("I schemat: \(found.title), \(Swedish.string(found.start, .dateTime.day().month(.wide))) kl. \(Swedish.time(found.start))")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                } else if searched == courseKey {
                    Text("Jag hittar ingen kommande tenta för kursen i schemat.").font(.app(11)).foregroundStyle(Paint.warning)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if topics.isEmpty {
                        MascotEmpty(pose: .walking, text: "Analysera gamla tentor först, så vet planen vad som ger poäng.", size: 100)
                    } else {
                        Inset {
                            Text("Hur det går").font(.app(14, .semibold))
                            let exams = store.analysedExams(for: courseKey)
                            let analysed = ExamAnalysis.topics(in: exams)
                            // What comes up most often is listed first.
                            let ordered = analysed.map(\.name)
                                + topics.filter { name in !analysed.contains { $0.id == name.lowercased() } }
                            ForEach(ordered, id: \.self) { name in
                                let found = analysed.first { $0.id == name.lowercased() }
                                TopicBars(name: name, onExams: found.map { ($0.examCount, exams.count) },
                                          mastery: Mastery.of(name, in: study.events))
                            }
                        }
                        if !study.sessions.isEmpty {
                            Inset {
                                Text("Dina utvärderingar").font(.app(14, .semibold))
                                ForEach(study.sessions.suffix(3).reversed()) { note in
                                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                                        Text(verbatim: Swedish.string(note.date, .dateTime.day().month(.abbreviated)))
                                            .font(.app(12, .semibold)).frame(width: 60, alignment: .leading)
                                        Text(note.feeling.title).font(.app(12, .medium)).frame(width: 50, alignment: .leading)
                                        Text(verbatim: note.text.isEmpty ? note.topics.joined(separator: " · ") : note.text)
                                            .font(.app(12)).foregroundStyle(Paint.muted)
                                    }
                                }
                            }
                        }
                        MissedDays(courseKey: courseKey, store: store, exam: exam)
                        let days = store.plan(for: courseKey, exam: exam)
                        Color.clear.frame(height: 0)
                            .onChange(of: days, initial: true) { store.logPlan(courseKey, exam: exam) }
                        if let exam, !days.isEmpty {
                            PlanEditor(courseKey: courseKey, store: store, exam: exam).id(courseKey)
                        }
                        if days.isEmpty {
                            Text("Välj ett tentadatum efter i dag för att få en plan.").font(.app(12))
                        }
                        ForEach(days) { day in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                // Only today can be ticked off ahead of time.
                                if Swedish.calendar.isDateInToday(day.date), !day.topics.isEmpty {
                                    let done = store.isDone(courseKey, day.date)
                                    DoneToggle(done: done) { store.setDone(courseKey, day.date, !done, topics: day.topics) }
                                } else {
                                    Color.clear.frame(width: 15, height: 1)
                                }
                                Text(verbatim: Swedish.string(day.date, .dateTime.weekday(.abbreviated).day().month()))
                                    .font(.app(12, .semibold)).frame(width: 110, alignment: .leading)
                                let ticked = Swedish.calendar.isDateInToday(day.date) ? store.doneTopics(courseKey, day.date) : nil
                                Text(verbatim: ticked?.joined(separator: " · ") ?? day.summary)
                                    .font(.app(12, day.isRehearsal ? .medium : .regular))
                                    .foregroundStyle(day.isRest || day.topics.isEmpty && !day.isRehearsal ? Paint.muted : Paint.ink)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct ConceptMapView: View {
    let courseKey: String
    let store: StudyStore
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var source: Citation?

    var body: some View {
        let links = store.study(courseKey).links
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PillButton(title: "Rita begreppskarta", icon: "point.3.connected.trianglepath.dotted", style: .dark) {
                    let model = ClaudeModel.forTask(.conceptMap, preferred: preferred)
                    Task { await store.makeMap(courseKey: courseKey, model: model) }
                }
                .disabled(store.isBusy(courseKey, "map"))
                RequestStatus(store: store, courseKey: courseKey, feature: "map")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if links.isEmpty {
                        MascotEmpty(pose: .thinking, text: "Ingen karta än.", size: 100)
                    } else {
                        CoverageText(coverage: store.study(courseKey).mapCoverage)
                        MapDrawing(links: links).frame(height: 420)
                        ForEach(links) { link in
                            Button {
                                let title = store.documents(for: courseKey).first { $0.id == link.documentID }?.title ?? ""
                                source = Citation(documentID: link.documentID, title: title, page: link.page, quote: link.quote)
                            } label: {
                                Label("\(link.from) → \(link.label) → \(link.to)", systemImage: "quote.opening")
                                    .font(.app(12)).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheet(item: $source) { SourceSheet(citation: $0, file: store.file(for: $0.documentID)) }
    }
}

/// The best connected concept in the middle and the rest on an ellipse around it.
private struct MapDrawing: View {
    let links: [ConceptLink]
    @Environment(\.theme) private var theme

    private var names: [String] {
        let counts = links.reduce(into: [String: Int]()) { $0[$1.from, default: 0] += 1; $0[$1.to, default: 0] += 1 }
        return counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
    }

    var body: some View {
        GeometryReader { geometry in
            let names = names
            let size = geometry.size
            let points = Dictionary(uniqueKeysWithValues: names.enumerated().map { index, name in
                let angle = Double(index - 1) / Double(max(1, names.count - 1)) * 2 * .pi - .pi / 2
                let point = index == 0 ? CGPoint(x: size.width / 2, y: size.height / 2)
                    : CGPoint(x: size.width / 2 + cos(angle) * (size.width / 2 - 80),
                              y: size.height / 2 + sin(angle) * (size.height / 2 - 24))
                return (name, point)
            })
            ZStack {
                Path { path in
                    for link in links {
                        guard let from = points[link.from], let to = points[link.to] else { continue }
                        path.move(to: from)
                        path.addLine(to: to)
                    }
                }
                .stroke(theme.line, lineWidth: 1.5)
                ForEach(names, id: \.self) { name in
                    Text(verbatim: name)
                        .font(.app(11, .semibold)).lineLimit(2).multilineTextAlignment(.center)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .frame(maxWidth: 150)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(Paint.onStrong)
                        .background(Paint.strong, in: RoundedRectangle(cornerRadius: 12))
                        .position(points[name] ?? .zero)
                }
            }
        }
    }
}
