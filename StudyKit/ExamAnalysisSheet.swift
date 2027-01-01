import SwiftUI

struct AnalysisState: Equatable {
    var progress: String?
    var problems: [String] = []
}

extension StudyStore {
    /// Sends each exam that has not been analysed, one at a time, and saves every finished one.
    func analyse(courseKey: String, model: ClaudeModel,
                 ask: ((String) async throws -> String)? = nil) async {
        guard analysis[courseKey]?.progress == nil else { return }
        let waiting = waitingExams(for: courseKey)
        var state = AnalysisState()
        for (index, exam) in waiting.enumerated() {
            state.progress = String(localized: "Läser tenta \(index + 1) av \(waiting.count) …")
            analysis[courseKey] = state
            let pages = pages(of: exam.id)
            let prompt = ExamAnalysis.prompt(pages: pages, knownTopics: ExamAnalysis.topics(in: analysedExams(for: courseKey)).map(\.name))
            do {
                let reply: String
                if let ask {
                    reply = try await ask(prompt.text)
                } else {
                    reply = try await AI.converse([.text(prompt.text)], system: ExamAnalysis.system, model: model)
                }
                if let extraction = ExamAnalysis.extraction(from: reply, pages: pages) {
                    save(extraction, wasCut: prompt.wasCut, of: exam.id)
                } else {
                    state.problems.append(String(localized: "\(exam.title): svaret gick inte att bekräfta."))
                }
            } catch {
                state.problems.append("\(exam.title): \(Self.describe(error))")
                // The next exam would fail the same way, so stop instead of using more of the limit.
                break
            }
        }
        state.progress = nil
        analysis[courseKey] = state
    }

    /// Exams with readable text that have not been analysed yet.
    func waitingExams(for courseKey: String) -> [StudyDocument] {
        documents(for: courseKey).filter { $0.kind == .exam && !$0.isAnalysed && $0.hasText && !$0.awaitsImageText }
    }
}

struct ExamAnalysisView: View {
    let courseKey: String
    let store: StudyStore
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var source: Citation?

    private var model: ClaudeModel { .forTask(.examAnalysis, preferred: preferred) }

    var body: some View {
        let exams = store.analysedExams(for: courseKey)
        let waiting = store.waitingExams(for: courseKey)
        let unreadable = store.documents(for: courseKey).filter { $0.kind == .exam && !$0.hasText && !$0.awaitsImageText }
        let state = store.analysis[courseKey] ?? AnalysisState()

        VStack(alignment: .leading, spacing: 12) {
            if let progress = state.progress {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(verbatim: progress).font(.app(13))
                }
            } else if !waiting.isEmpty {
                HStack(spacing: 12) {
                    PillButton(title: "Analysera", icon: "sparkles", style: .dark) {
                        Task { await store.analyse(courseKey: courseKey, model: model) }
                    }
                    VStack(alignment: .leading) {
                        Text("Tentor som skickas till \(AIProvider.current.name): \(waiting.count), en fråga per tenta.")
                        Text(model.name)
                    }
                    .font(.app(12)).foregroundStyle(Paint.muted)
                }
            }
            ForEach(state.problems, id: \.self) { warning(Text(verbatim: $0)) }
            ForEach(unreadable) { warning(Text("\($0.title) saknar läsbar text och kan inte analyseras.")) }

            if store.documents(for: courseKey).contains(where: { $0.kind == .exam && $0.awaitsImageText }) {
                Text("Snø läser fortfarande texten i tentans bilder.").font(.app(12)).foregroundStyle(Paint.muted)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if exams.isEmpty {
                        MascotEmpty(pose: .thinking, text: "Ingen analys än.", size: 100)
                    } else {
                        Text("Analyserade tentor: \(exams.count)").font(.app(12)).foregroundStyle(Paint.muted)
                        let topics = ExamAnalysis.topics(in: exams)
                        overview(topics, of: exams.count)
                        ForEach(topics) { topic($0, of: exams.count) }
                        Text("Tentorna").font(.app(15, .medium)).padding(.top, 8)
                        ForEach(exams) { exam($0) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Det här visar vad gamla tentor har innehållit, inte vad nästa tenta kommer att innehålla.")
                .font(.app(11)).foregroundStyle(Paint.muted)
        }
        .sheet(item: $source) { SourceSheet(citation: $0, file: store.file(for: $0.documentID)).inOwnWindow() }
    }

    private func topic(_ topic: ExamTopic, of total: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: topic.name).font(.app(14, .semibold))
                Spacer()
                Text("I \(topic.examCount) av \(total) tentor").font(.app(12, .medium))
                if let points = topic.averagePoints {
                    Text("Snitt \(points.formatted(.number.precision(.fractionLength(0...1)))) p")
                        .font(.app(12)).foregroundStyle(Paint.muted)
                }
            }
            ForEach(topic.sources) { entry in
                Button {
                    source = Citation(documentID: entry.examID, title: entry.examTitle, page: entry.page, quote: entry.quote)
                } label: {
                    Text("\(entry.examTitle), sida \(entry.page)")
                        .font(.app(11))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Paint.surface, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
    }

    /// What comes up most often, at a glance.
    private func overview(_ topics: [ExamTopic], of total: Int) -> some View {
        Inset {
            Text("Viktiga områden").font(.app(14, .semibold))
            ForEach(topics.prefix(6)) { topic in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: topic.name).font(.app(12, .medium))
                    LabelledBar(label: "På tentorna", value: Double(topic.examCount) / Double(max(1, total)),
                                detail: Text("I \(topic.examCount) av \(total) tentor"))
                }
            }
        }
    }

    private func exam(_ exam: AnalysedExam) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: exam.title).font(.app(12, .medium))
            Group {
                if let max = exam.maxPoints {
                    Text("Poäng hittade: \(exam.foundPoints.formatted()) av \(max.formatted())")
                } else {
                    Text("Poäng hittade: \(exam.foundPoints.formatted())")
                }
            }
            .font(.app(11)).foregroundStyle(Paint.muted)
            if exam.sumIsOff { warning(Text("Summan stämmer inte med tentans maxpoäng. Kontrollera mot tentan.")) }
            if exam.rejected > 0 { warning(Text("Uppgifter som inte kunde bekräftas och därför saknas: \(exam.rejected)")) }
            if exam.wasCut { warning(Text("Tentan var för lång. Slutet har inte analyserats.")) }
        }
    }

    private func warning(_ text: Text) -> some View {
        Label { text } icon: { Image(systemName: "exclamationmark.triangle") }
            .font(.app(11)).foregroundStyle(Paint.warning)
    }
}
