import SwiftUI
import UniformTypeIdentifiers

/// A typed solution, photos of a handwritten one, or both.
struct SolutionInput: View {
    @Binding var text: String
    @Binding var files: [URL]
    @State private var picking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Skriv din lösning, eller bifoga ett foto …", text: $text, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...8)
            HStack(spacing: 8) {
                PillButton(title: "Bifoga foto eller PDF", icon: "paperclip") { picking = true }
                ForEach(files, id: \.self) { file in
                    Button { files.removeAll { $0 == file } } label: {
                        Label(file.lastPathComponent, systemImage: "xmark")
                            .font(.app(11)).lineLimit(1)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Paint.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Ta bort bilagan")
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image, .pdf], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { files += urls }
        }
    }
}

struct GradingView: View {
    let grading: Grading

    var body: some View {
        Inset {
            HStack {
                if let points = grading.points, let max = grading.maxPoints {
                    Text("Bedömning: \(points.formatted()) av \(max.formatted()) p").font(.app(15, .semibold))
                } else if let score = grading.score {
                    Text("Ungefär \(score.formatted(.percent.precision(.fractionLength(0)))) rätt").font(.app(15, .semibold))
                } else {
                    Text("Bedömning utan poäng").font(.app(15, .semibold))
                }
                Spacer()
                if grading.usedAnswerKey, grading.keyWasGenerated == true {
                    Text("Jämförd med Clådes egen lösning").font(.app(11)).foregroundStyle(Paint.muted)
                } else if grading.usedAnswerKey {
                    Text("Jämförd med facit").font(.app(11)).foregroundStyle(Paint.muted)
                } else {
                    Text("Utan facit, Clådes egen bedömning").font(.app(11)).foregroundStyle(Paint.warning)
                }
            }
            if grading.attachmentsWereCut == true {
                Label("Bara de första 6 bilderna eller sidorna skickades. Resten är inte rättat.",
                      systemImage: "exclamationmark.triangle")
                    .font(.app(11)).foregroundStyle(Paint.warning)
            }
            AnswerText(text: grading.summary)
            ForEach(Array(grading.steps.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon(step.status)).accessibilityLabel(Text(verbatim: step.status.rawValue))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: step.status.rawValue.capitalized).font(.app(11, .bold))
                        AnswerText(text: step.text, size: 12)
                    }
                }
                .foregroundStyle(step.status == .wrong ? Paint.warning : .ink)
            }
            if !grading.reading.isEmpty {
                DisclosureGroup("Så här läste Clåde din lösning") {
                    AnswerText(text: grading.reading, size: 12).frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.app(12))
            }
        }
    }

    private func icon(_ status: GradedStep.Status) -> String {
        switch status {
        case .right: "checkmark.circle"
        case .wrong: "xmark.circle"
        case .followOn: "arrow.turn.down.right"
        case .unclear: "questionmark.circle"
        }
    }
}

struct GradeView: View {
    let courseKey: String
    let store: StudyStore
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet

    private var draft: Binding<Draft> {
        Binding(get: { store.drafts["\(courseKey)|grade"] ?? Draft() }, set: { store.drafts["\(courseKey)|grade"] = $0 })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Uppgiften").font(.app(13, .semibold))
                TextField("Klistra in eller skriv uppgiften …", text: draft.task, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...6)
                HStack(spacing: 12) {
                    TextField("Maxpoäng", text: draft.maxPoints).textFieldStyle(.roundedBorder).frame(width: 90)
                    Picker("Facit", selection: draft.answerKey) {
                        Text("Inget facit").tag(UUID?.none)
                        ForEach(store.documents(for: courseKey)) { Text(verbatim: $0.title).tag(UUID?.some($0.id)) }
                    }
                    .frame(maxWidth: 340)
                }
                Text("Din lösning").font(.app(13, .semibold))
                SolutionInput(text: draft.solution, files: draft.files)
                HStack(spacing: 12) {
                    PillButton(title: "Rätta", icon: "checkmark.seal", style: .dark, action: grade)
                        .disabled(store.isBusy(courseKey, "grade"))
                    RequestStatus(store: store, courseKey: courseKey, feature: "grade")
                }
                ForEach(Array(store.study(courseKey).gradings.prefix(5).enumerated()), id: \.offset) { _, grading in
                    Text(verbatim: grading.task).font(.app(12, .medium)).lineLimit(2).padding(.top, 8)
                    GradingView(grading: grading)
                }
            }
        }
    }

    private func grade() {
        let value = draft.wrappedValue
        let text = value.task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !value.solution.isEmpty || !value.files.isEmpty else { return }
        let max = Double(value.maxPoints.replacingOccurrences(of: ",", with: "."))
        let model = ClaudeModel.forTask(.grading, preferred: preferred)
        Task {
            if await store.grade(courseKey: courseKey, task: text, solution: value.solution, files: value.files,
                                 answerKey: value.answerKey, maxPoints: max, model: model) {
                draft.wrappedValue.solution = ""
                draft.wrappedValue.files = []
            }
        }
    }
}

struct PracticeView: View {
    let courseKey: String
    let store: StudyStore
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @State private var count = 3
    @State private var confirmReplace = false

    private var tasks: [PracticeTask] { store.study(courseKey).practice }
    private var model: ClaudeModel { .forTask(.practice, preferred: preferred) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Stepper("Uppgifter: \(count)", value: $count, in: 1...6).font(.app(12))
                PillButton(title: "Skapa övningstenta", icon: "sparkles", style: .dark) {
                    if tasks.isEmpty { make() } else { confirmReplace = true }
                }
                .disabled(store.isBusy(courseKey, "practice"))
                RequestStatus(store: store, courseKey: courseKey, feature: "practice")
            }
            Text("Uppgifterna är skrivna av AI efter dina gamla tentor och kan innehålla fel.")
                .font(.app(11)).foregroundStyle(Paint.muted)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if tasks.isEmpty {
                        MascotEmpty(pose: .determined, text: "Ingen övningstenta än. Analysera gamla tentor först för bäst resultat.", size: 100)
                    }
                    ForEach(tasks) { PracticeTaskView(courseKey: courseKey, store: store, task: $0, model: model) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .confirmationDialog("Ersätta övningstentan och dina svar?", isPresented: $confirmReplace) {
            Button("Skapa ny", role: .destructive, action: make)
        }
    }

    private func make() {
        Task { await store.makePractice(courseKey: courseKey, count: count, model: model) }
    }
}

private struct PracticeTaskView: View {
    let courseKey: String
    let store: StudyStore
    let task: PracticeTask
    let model: ClaudeModel
    @State private var showSolution = false

    private var draft: Binding<Draft> {
        let key = "\(courseKey)|practice|\(task.id)"
        return Binding(get: { store.drafts[key] ?? Draft(solution: task.answer) }, set: { store.drafts[key] = $0 })
    }

    var body: some View {
        Inset {
            Text("\(task.topic) · \(task.points.formatted()) p").font(.app(12, .bold))
            AnswerText(text: task.text)
            SolutionInput(text: draft.solution, files: draft.files)
            HStack(spacing: 10) {
                PillButton(title: "Rätta", icon: "checkmark.seal", style: .dark) {
                    let value = draft.wrappedValue
                    guard !value.solution.isEmpty || !value.files.isEmpty else { return }
                    Task { await store.gradePractice(courseKey: courseKey, task: task.id, answer: value.solution, files: value.files, model: model) }
                }
                .disabled(store.isBusy(courseKey, "practice"))
                PillButton(title: showSolution ? "Dölj lösningen" : "Visa lösningen") { showSolution.toggle() }
            }
            if showSolution {
                if task.confirmed == false {
                    Label("Uträkningen kunde inte bekräftas. Lita inte på svaret utan att räkna själv.",
                          systemImage: "exclamationmark.triangle")
                        .font(.app(11)).foregroundStyle(Paint.warning)
                }
                AnswerText(text: task.solution, size: 12)
            }
            if let grading = task.grading { GradingView(grading: grading) }
        }
    }
}
