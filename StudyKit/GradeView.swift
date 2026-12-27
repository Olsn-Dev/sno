import SwiftUI
import UniformTypeIdentifiers

/// Grading: one task, typed in or picked from an uploaded exam, or a whole exam.
struct GradeView: View {
    let courseKey: String
    let store: StudyStore
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet

    private var draft: Binding<Draft> {
        Binding(get: { store.drafts["\(courseKey)|grade"] ?? Draft() }, set: { store.drafts["\(courseKey)|grade"] = $0 })
    }
    private var model: ClaudeModel { .forTask(.grading, preferred: preferred) }
    private var examFiles: [StudyDocument] { store.documents(for: courseKey).filter { $0.kind == .exam } }

    var body: some View {
        let value = draft.wrappedValue
        let exam = value.examID.flatMap { store.exam($0, in: courseKey) }
        VStack(alignment: .leading, spacing: 10) {
            CapsulePicker(options: [false, true], selection: draft.wholeExam) { Text($0 ? "Hela tentan" : "En uppgift") }
                .countsAsStudy(courseKey, on: value)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    examPicker(value)
                    if value.wholeExam {
                        if let exam, !ExamGrading.hasClearNumbers(exam.tasks) {
                            Text("Tentans uppgifter har inte egna nummer, så hela tentan kan inte rättas. Rätta en uppgift i taget.")
                                .font(.app(12)).foregroundStyle(Paint.warning)
                        } else if let exam {
                            WholeExamView(courseKey: courseKey, store: store, exam: exam, draft: draft, model: model)
                        }
                    } else {
                        single(value, exam)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private func examPicker(_ value: Draft) -> some View {
        PillPicker(title: "Tenta", selection: Binding(get: { value.examID }, set: { id in
            draft.wrappedValue.examID = id
            draft.wrappedValue.taskNumber = ""
            draft.wrappedValue.part = ""
            draft.wrappedValue.maxPoints = ""
            draft.wrappedValue.limits = ""
            draft.wrappedValue.pages = []
            draft.wrappedValue.unread = []
            draft.wrappedValue.answerKey = examFiles.first { $0.id == id }
                .flatMap { ExamGrading.suggestedKey(for: $0, among: store.documents(for: courseKey)) }
        }), options: [UUID?.none] + examFiles.map { $0.id }, name: { id in
            examFiles.first { $0.id == id }?.title
                ?? (value.wholeExam ? String(localized: "Välj en tenta") : String(localized: "Skriv in uppgiften själv"))
        }, width: 400)
        if let file = examFiles.first(where: { $0.id == value.examID }), file.awaitsImageText {
            Text("Snø läser fortfarande texten i tentans bilder.").font(.app(12))
        } else if let file = examFiles.first(where: { $0.id == value.examID }), !file.hasText {
            Text("Tentan har ingen läsbar text, till exempel för att den är skannad. Skriv in uppgiften själv i stället.")
                .font(.app(12)).foregroundStyle(Paint.warning)
        } else if value.examID != nil, value.examID.flatMap({ store.exam($0, in: courseKey) }) == nil {
            HStack(spacing: 10) {
                Text("Tentan måste analyseras först. Tentor att skicka: \(store.waitingExams(for: courseKey).count).")
                    .font(.app(12))
                PillButton(title: "Analysera", icon: "sparkles", style: .dark) {
                    let model = ClaudeModel.forTask(.examAnalysis, preferred: preferred)
                    Task { await store.analyse(courseKey: courseKey, model: model) }
                }
            }
            if let progress = store.analysis[courseKey]?.progress { Text(verbatim: progress).font(.app(12)) }
            ForEach(store.analysis[courseKey]?.problems ?? [], id: \.self) { problem in
                Text(verbatim: problem).font(.app(12)).foregroundStyle(Paint.warning)
            }
        }
    }

    @ViewBuilder private func single(_ value: Draft, _ exam: AnalysedExam?) -> some View {
        if let exam {
            HStack(spacing: 12) {
                PillPicker(title: "Uppgift", selection: Binding(get: { value.taskNumber }, set: { number in
                    draft.wrappedValue.taskNumber = number
                    prefill(exam)
                }), options: [""] + store.taskNumbers(exam), name: { number in
                    guard !number.isEmpty else { return String(localized: "Välj") }
                    let task = exam.tasks.first { ExamGrading.number(of: $0) == number }
                    return "\(number). \(task?.title ?? "")"
                })
                TextField("Deluppgift", text: Binding(get: { value.part }, set: {
                    draft.wrappedValue.part = $0
                    prefill(exam)
                }))
                .snoField().frame(width: 100)
            }
        } else if value.examID == nil {
            Text("Uppgiften").font(.app(13, .semibold))
            TextField("Klistra in eller skriv uppgiften …", text: draft.task, axis: .vertical)
                .snoField().lineLimit(2...6)
        }
        HStack(spacing: 12) {
            TextField("Maxpoäng", text: draft.maxPoints).snoField().frame(width: 90)
            AnswerKeyPicker(documents: store.documents(for: courseKey), selection: draft.answerKey)
        }
        Text("Din lösning").font(.app(13, .semibold))
        SolutionInput(text: draft.solution, files: draft.files)
            .onChange(of: value.files) { if let exam { detect(exam) } }
        HStack(spacing: 12) {
            PillButton(title: "Rätta", icon: "checkmark.seal", style: .dark) { grade(exam) }
                .disabled(store.isBusy(courseKey, "grade"))
            RequestStatus(store: store, courseKey: courseKey, feature: "grade")
        }
        ForEach(Array(store.study(courseKey).gradings.prefix(5).enumerated()), id: \.offset) { _, grading in
            Text(verbatim: grading.task).font(.app(12, .medium)).lineLimit(2).padding(.top, 8)
            GradingView(grading: grading)
        }
    }

    private func prefill(_ exam: AnalysedExam) {
        let value = draft.wrappedValue
        let points = store.taskPoints(exam, number: value.taskNumber, part: value.part.trimmingCharacters(in: .whitespaces))
        draft.wrappedValue.maxPoints = points.map { $0.formatted() } ?? ""
    }

    /// Suggests the task from the heading of the photo. The student can change it, and nothing is sent.
    private func detect(_ exam: AnalysedExam) {
        guard draft.wrappedValue.taskNumber.isEmpty, let file = draft.wrappedValue.files.first else { return }
        Task {
            guard let image = await Task.detached(operation: { SolutionImages.jpegs(from: file).first }).value else { return }
            let lines = await TextReader.lines(in: image)
            let found = ExamGrading.headings(in: Array(lines.prefix(5)), valid: Set(store.taskNumbers(exam)))
            guard found.count == 1, draft.wrappedValue.taskNumber.isEmpty else { return }
            draft.wrappedValue.taskNumber = found[0].number
            draft.wrappedValue.part = found[0].letter ?? ""
            prefill(exam)
        }
    }

    private func grade(_ exam: AnalysedExam?) {
        let value = draft.wrappedValue
        guard !value.solution.isEmpty || !value.files.isEmpty else { return }
        let max = Double(value.maxPoints.replacingOccurrences(of: ",", with: "."))
        let task = value.task.trimmingCharacters(in: .whitespacesAndNewlines)
        if exam != nil, value.taskNumber.isEmpty { return }
        if exam == nil, value.examID != nil || task.isEmpty { return }
        Task {
            let done: Bool
            if let exam {
                done = await store.gradeExamTask(courseKey: courseKey, examID: exam.id, number: value.taskNumber,
                                                 part: value.part.trimmingCharacters(in: .whitespaces),
                                                 solution: value.solution, files: value.files,
                                                 answerKey: value.answerKey, maxPoints: max, model: model)
            } else {
                done = await store.grade(courseKey: courseKey, task: task, solution: value.solution, files: value.files,
                                         answerKey: value.answerKey, maxPoints: max, model: model)
            }
            if done {
                draft.wrappedValue.solution = ""
                draft.wrappedValue.files = []
            }
        }
    }
}

private struct AnswerKeyPicker: View {
    let documents: [StudyDocument]
    @Binding var selection: UUID?

    var body: some View {
        PillPicker(title: "Facit", selection: $selection, options: [UUID?.none] + documents.map { $0.id }, name: { id in
            documents.first { $0.id == id }?.title ?? String(localized: "Inget facit")
        }, width: 240)
    }
}

struct WholeExamView: View {
    let courseKey: String
    let store: StudyStore
    let exam: AnalysedExam
    @Binding var draft: Draft
    let model: ClaudeModel
    @State private var picking = false
    @State private var reading = false

    var body: some View {
        let numbers = store.taskNumbers(exam)
        let attempt = store.study(courseKey).attempts[exam.id.uuidString]
        let waiting = store.tasksToSend(courseKey: courseKey, exam: exam, pages: draft.pages, answerKey: draft.answerKey)
        let busy = store.isBusy(courseKey, "exam")

        AnswerKeyPicker(documents: store.documents(for: courseKey), selection: $draft.answerKey)
        HStack(spacing: 10) {
            PillButton(title: "Lägg till lösningar", icon: "paperclip") { picking = true }
            if !draft.pages.isEmpty || !draft.unread.isEmpty {
                PillButton(title: "Rensa") {
                    draft.pages = []
                    draft.unread = []
                }
            }
            if reading {
                ProgressView().controlSize(.small)
                Text("Läser rubrikerna på datorn …").font(.app(12))
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image, .pdf], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            reading = true
            Task {
                let added = await store.solutionPages(urls, exam: exam)
                draft.pages += added.pages
                draft.unread += added.unread
                reading = false
            }
        }
        if !draft.pages.isEmpty {
            Text("Kontrollera vilka uppgifter varje sida hör till.").font(.app(12)).foregroundStyle(Paint.muted)
        }
        if !draft.unread.isEmpty {
            warning("Kunde inte läsas: \(draft.unread.joined(separator: ", ")). Tryck Rensa och lägg till dem igen.")
        }
        ForEach($draft.pages) { $page in
            SolutionPageRow(page: $page, numbers: numbers)
        }
        if draft.pages.contains(where: { $0.tasks.isEmpty }) {
            warning("Sidor utan vald uppgift skickas inte.")
        }
        if !draft.pages.isEmpty {
            let unsolved = store.unsolvedTasks(courseKey: courseKey, exam: exam, pages: draft.pages)
            if !unsolved.isEmpty {
                warning("Räknas som inte lösta, 0 poäng: uppgift \(unsolved.joined(separator: ", "))")
            }
            HStack(spacing: 12) {
                PillButton(title: "Rätta tentan", icon: "checkmark.seal", style: .dark) {
                    let pages = draft.pages
                    let key = draft.answerKey
                    Task { await store.gradeWholeExam(courseKey: courseKey, examID: exam.id, pages: pages, answerKey: key, model: model) }
                }
                .disabled(busy || reading || !draft.unread.isEmpty)
                if busy { PillButton(title: "Stoppa efter uppgiften") { store.stopRequested.insert(courseKey) } }
                Text("Frågor till \(AIProvider.current.name): \(waiting.count), en per uppgift.").font(.app(12)).foregroundStyle(Paint.muted)
            }
        }
        RequestStatus(store: store, courseKey: courseKey, feature: "exam")
        if let attempt { summary(attempt, numbers: numbers) }
    }

    @ViewBuilder private func summary(_ attempt: ExamAttempt, numbers: [String]) -> some View {
        let total = attempt.total(tasks: numbers)
        let limits = ExamGrading.gradeLimits(in: store.pages(of: exam.id).joined(separator: "\n"))
            ?? ExamGrading.limits(from: draft.limits)
        // A grade is only shown when the tasks add up to what the exam says it is worth.
        let complete = exam.maxPoints != nil && !exam.sumIsOff

        Inset {
            if let total {
                Text("Uppskattat resultat: \(total.formatted()) av \((exam.maxPoints ?? exam.foundPoints).formatted()) p")
                    .font(.app(18, .semibold))
                if complete, let limits {
                    Text("Det hade gett betyg \(ExamGrading.grade(for: total, limits: limits)).").font(.app(14, .medium))
                } else if !complete {
                    warning("Uppgifternas poäng stämmer inte med tentans max, så inget betyg visas.")
                } else {
                    TextField("Gränser för 3, 4 och 5, till exempel 14 18 21,5", text: $draft.limits)
                        .snoField().frame(maxWidth: 360)
                }
            } else if numbers.contains(where: { attempt.results[$0]?.grading.map { $0.points == nil } ?? false }) {
                Text("En uppgift fick ingen poäng, så ingen totalpoäng visas. Rätta om den, eller välj ett facit.")
                    .font(.app(13, .medium))
            } else {
                Text("Alla uppgifter är inte rättade än, så ingen totalpoäng visas.").font(.app(13, .medium))
            }
            ForEach(numbers, id: \.self) { number in
                if let result = attempt.results[number] {
                    if let grading = result.grading {
                        DisclosureGroup {
                            if draft.pages.contains(where: { $0.tasks.contains(number) }) {
                                PillButton(title: "Rätta om") {
                                    let pages = draft.pages
                                    let key = draft.answerKey
                                    Task {
                                        await store.gradeWholeExam(courseKey: courseKey, examID: exam.id, pages: pages,
                                                                   answerKey: key, model: model, only: number)
                                    }
                                }
                                .disabled(store.isBusy(courseKey, "exam"))
                            }
                            GradingView(grading: grading)
                        } label: {
                            Text("Uppgift \(number): \(grading.points.map { "\($0.formatted()) p" } ?? "utan poäng")")
                                .font(.app(13, .medium))
                        }
                    } else {
                        Text("Uppgift \(number): inte löst, 0 p").font(.app(13))
                    }
                } else {
                    Text("Uppgift \(number): inte rättad").font(.app(13)).foregroundStyle(Paint.warning)
                }
            }
        }
    }

    private func warning(_ text: LocalizedStringKey) -> some View {
        Label(text, systemImage: "exclamationmark.triangle").font(.app(11)).foregroundStyle(Paint.warning)
    }
}

private struct SolutionPageRow: View {
    @Binding var page: SolutionPage
    let numbers: [String]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let image = NSImage(data: page.image) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: 44, height: 60).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: page.name).font(.app(11)).lineLimit(1)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(numbers, id: \.self) { number in
                        PillButton(title: "Uppg. \(number)", style: page.tasks.contains(number) ? .dark : .light) {
                            page.tasks.formSymmetricDifference([number])
                        }
                    }
                }
            }
        }
    }
}
