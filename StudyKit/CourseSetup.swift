import SwiftUI
import UniformTypeIdentifiers

/// The first thing seen in a course without a plan: Snø asks for one thing at a time, and every step can be skipped.
struct CourseSetupView: View {
    let courseKey: String
    let store: StudyStore
    @AppStorage("cladeModel") private var preferred = ClaudeModel.sonnet
    @Environment(AppState.self) private var state
    /// Where the student has moved to. Until then it follows what is already done.
    @State private var chosenStep: Int?
    @State private var picking = false
    @State private var pickedKind = MaterialKind.exam
    @State private var importing = false
    @State private var problems: [String] = []

    private static let last = 4

    private var exam: Date? {
        state.examDate(for: courseKey, chosen: store.study(courseKey).examDate)
    }

    private var step: Int {
        if let chosenStep { return chosenStep }
        if exam == nil { return 1 }
        if store.documents(for: courseKey).isEmpty { return 2 }
        return store.plan(for: courseKey, exam: exam).isEmpty ? Self.last : 3
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Mascot(pose: pose, size: 72)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Steg \(step) av \(Self.last)").font(.app(11)).foregroundStyle(Paint.muted)
                        Text(title).font(.app(20, .medium))
                    }
                }
                switch step {
                case 1: dateStep
                case 2: materialStep
                case 3: timeStep
                default: planStep
                }
                HStack(spacing: 10) {
                    if step > 1 { PillButton(title: "Tillbaka") { chosenStep = step - 1 } }
                    if step < Self.last {
                        PillButton(title: ready ? "Nästa" : "Hoppa över", style: ready ? .dark : .light) {
                            chosenStep = step + 1
                        }
                    }
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            // To the left, under the tabs, like the rest of the course page.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { add(urls) }
        }
        // A plan for an exam that has been is over, so a new date has to be approved again.
        .onAppear {
            guard let exam, exam < Swedish.calendar.startOfDay(for: .now), store.study(courseKey).planReady else { return }
            store.update(courseKey) { $0.planReady = false }
        }
    }

    private var title: LocalizedStringKey {
        switch step {
        case 1: "När är tentan?"
        case 2: "Lägg till ditt material"
        case 3: "Hur många nivåer om dagen?"
        default: "Din bana"
        }
    }

    private var pose: MascotPose {
        switch step {
        case 1: .waving
        case 2: .reading
        case 3: .thinking
        default: .determined
        }
    }

    /// The step has what it asks for.
    private var ready: Bool {
        switch step {
        case 1: exam != nil
        case 2: !store.documents(for: courseKey).isEmpty
        default: true
        }
    }

    @ViewBuilder private var dateStep: some View {
        DateField(label: "Tentadatum", date: Binding(
            get: { exam ?? .now },
            set: { date in
                // Stays here until "Nästa", so that the calendar is not closed by the first click in it.
                chosenStep = 1
                store.update(courseKey) { $0.examDate = date }
            }), unset: exam == nil)
            .font(.app(13))
        if let found = state.scheduledExam(for: courseKey) {
            Text("I schemat: \(found.title), \(Swedish.string(found.start, .dateTime.day().month(.wide))) kl. \(Swedish.time(found.start))")
                .font(.app(12)).foregroundStyle(Paint.muted)
        }
    }

    @ViewBuilder private var materialStep: some View {
        Text("Gamla tentor visar vad som ger poäng. Välj här, eller dra in PDF:er i rutan till vänster.")
            .font(.app(13))
        HStack(spacing: 8) {
            pick("Gamla tentor", .exam)
            pick("Kursbok", .book)
            pick("Anteckningar", .notes)
        }
        .disabled(importing)
        if importing {
            ProgressView().controlSize(.small)
        } else if !store.documents(for: courseKey).isEmpty {
            Text("Tillagda filer: \(store.documents(for: courseKey).count)").font(.app(12, .medium))
        }
        ForEach(problems, id: \.self) { problem in
            Text(verbatim: problem).font(.app(12)).foregroundStyle(Paint.warning)
        }
    }

    private var timeStep: some View {
        Stepper("Nivåer per dag: \(store.study(courseKey).levelsPerDay)", value: Binding(
            get: { store.study(courseKey).levelsPerDay },
            set: { levels in store.update(courseKey) { $0.levelsPerDay = levels } }), in: 1...PlanTalk.most)
            .fixedSize()
            .font(.app(13))
    }

    @ViewBuilder private var planStep: some View {
        let waiting = store.waitingExams(for: courseKey).count
        let analysis = store.analysis[courseKey]
        let days = store.plan(for: courseKey, exam: exam)
        if let progress = analysis?.progress {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(verbatim: progress).font(.app(12))
            }
        } else if waiting > 0 {
            Text("Tentor som skickas till \(AIProvider.current.name): \(waiting), en fråga per tenta.").font(.app(13))
            PillButton(title: "Gå igenom tentorna", icon: "sparkles", style: .dark) {
                let model = ClaudeModel.forTask(.examAnalysis, preferred: preferred)
                Task { await store.analyse(courseKey: courseKey, model: model) }
            }
        }
        ForEach(analysis?.problems ?? [], id: \.self) { Text(verbatim: $0).font(.app(11)).foregroundStyle(Paint.warning) }
        if !days.isEmpty {
            Text("Klart! Ämnen på banan: \(store.topicNames(for: courseKey).count). Du kan ändra planen senare under Mer.")
                .font(.app(13))
            Text("Hur vill du lära dig?").font(.app(13, .semibold))
            ApproachView(courseKey: courseKey, store: store, exam: exam) {
                store.update(courseKey) { $0.planReady = true }
            }
        } else if waiting == 0, analysis?.progress == nil {
            if exam.map({ $0 < .now }) != false {
                Text("Välj ett tentadatum efter i dag för att få en plan.").font(.app(13))
            } else {
                Text("Banan byggs av ämnena i gamla tentor. Lägg till minst en, eller börja chatta så länge.")
                    .font(.app(13))
                HStack(spacing: 8) {
                    PillButton(title: "Lägg till gamla tentor", icon: "plus") { chosenStep = 2 }
                    PillButton(title: "Börja chatta", icon: "bubble.left") { state.setStudyTool(.chat, for: courseKey) }
                }
            }
        }
    }

    private func pick(_ title: LocalizedStringKey, _ kind: MaterialKind) -> some View {
        PillButton(title: title, icon: "plus") {
            pickedKind = kind
            picking = true
        }
    }

    private func add(_ urls: [URL]) {
        guard !importing else { return }
        chosenStep = 2
        importing = true
        problems = []
        let kind = pickedKind
        Task {
            for url in urls {
                do {
                    try await store.add(pdfAt: url, courseKey: courseKey, kind: kind)
                } catch {
                    problems.append(MaterialCard.describe(error, url.lastPathComponent))
                }
            }
            importing = false
        }
    }
}
