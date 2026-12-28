import Foundation
import SwiftData

@Model
final class CourseStudyRecord {
    @Attribute(.unique) var courseKey: String
    var data: Data

    init(courseKey: String, data: Data) {
        self.courseKey = courseKey
        self.data = data
    }
}

/// How Claude is reached. Replaced in tests.
typealias Ask = @Sendable ([ClaudeCLI.Block], String, ClaudeModel) async throws -> String

enum CoachError: Error {
    case unconfirmed, unreadableAttachment, noText, needsTopic
}

/// Something typed but not yet graded, kept while the student looks at other tabs.
struct Draft: Equatable {
    var task = ""
    var solution = ""
    var files: [URL] = []
    var answerKey: UUID?
    var maxPoints = ""
    var examID: UUID?
    var taskNumber = ""
    var part = ""
    var wholeExam = false
    var pages: [SolutionPage] = []
    /// Attached files that could not be read. Nothing is graded until they are dealt with.
    var unread: [String] = []
    var limits = ""
}

/// The features that call Claude. Each one runs only when the student presses a button.
struct PlanKey: Hashable {
    let course: String
    let exam: Date
    let day: Date
}

extension StudyStore {
    func isBusy(_ courseKey: String, _ feature: String) -> Bool { busy.contains("\(courseKey)|\(feature)") }
    func problem(_ courseKey: String, _ feature: String) -> String? { problems["\(courseKey)|\(feature)"] }

    /// Runs one request at a time per course and feature, and keeps the error to show.
    @discardableResult
    func perform(_ courseKey: String, _ feature: String, _ work: () async throws -> Void) async -> Bool {
        let key = "\(courseKey)|\(feature)"
        guard !busy.contains(key) else { return false }
        busy.insert(key)
        problems[key] = nil
        defer { busy.remove(key) }
        do {
            try await work()
            return true
        } catch CoachError.unconfirmed {
            problems[key] = String(localized: "Svaret gick inte att bekräfta. Inget sparades.")
        } catch CoachError.unreadableAttachment {
            problems[key] = String(localized: "Bilagan kunde inte läsas. Inget skickades.")
        } catch CoachError.noText {
            problems[key] = String(localized: "Kursen har inget material med läsbar text.")
        } catch CoachError.needsTopic {
            problems[key] = String(localized: "Materialet är stort. Skriv ett område först.")
        } catch {
            problems[key] = Self.describe(error)
        }
        return false
    }

    func materialPages(for courseKey: String, excluding: Set<UUID> = []) -> (pages: [MaterialPage], documents: [UUID]) {
        var documents = documents(for: courseKey)
        // A whole book would crowd out the lecture material. It counts only when nothing else is left to read.
        if documents.contains(where: { $0.kind != .book && $0.hasText && !excluding.contains($0.id) }) {
            documents.removeAll { $0.kind == .book }
        }
        let all = documents.filter { !excluding.contains($0.id) }.flatMap { document in
            pages(of: document.id).enumerated().map {
                MaterialPage(documentID: document.id, title: document.title, number: $0.offset + 1,
                             text: $0.element, isNotes: document.kind == .notes)
            }
        }
        return (all, documents.map(\.id))
    }

    /// The pages that best match, as the same tagged text the chat sends.
    private func excerpt(_ courseKey: String, about query: String) -> (text: String, pages: [MaterialPage], documents: [UUID]) {
        let material = materialPages(for: courseKey)
        let chosen = Tutor.selection(from: material.pages, for: query).text
        let text = chosen.map {
            let number = (material.documents.firstIndex(of: $0.documentID) ?? 0) + 1
            return "<page doc=\"\(number)\" file=\"\($0.title)\" page=\"\($0.number)\">\n\($0.text)\n</page>"
        }.joined(separator: "\n")
        return (text, chosen, material.documents)
    }

    func topicNames(for courseKey: String) -> [String] {
        var names = ExamAnalysis.topics(in: analysedExams(for: courseKey)).map(\.name)
        for event in study(courseKey).events where !names.contains(where: { $0.lowercased() == event.topic.lowercased() }) {
            names.append(event.topic)
        }
        return names
    }

    /// Returns true when a grading was made and saved.
    @discardableResult
    func grade(courseKey: String, task: String, solution: String, files: [URL], answerKey: UUID?,
               maxPoints: Double?, model: ClaudeModel) async -> Bool {
        await perform(courseKey, "grade") {
            let images = try await solutionImages(files, solution: solution)
            var result = try await verdict(courseKey: courseKey, task: task, solution: solution, images: images,
                                           key: answerKey.map { keyContent($0, task: task) },
                                           maxPoints: maxPoints, model: model)
            result.attachmentsWereCut = SolutionImages.exceedsLimit(files)
            update(courseKey) {
                $0.gradings.insert(result, at: 0)
                $0.record(topic: result.topic, score: result.score)
                $0.remember(result, task: task)
            }
        }
    }

    struct AnswerKey {
        var text = ""
        var pages: [(file: URL, number: Int)] = []
        var generated = false
    }

    /// The pages of the answer key that match the task, as text and as images. A scanned key is sent as images.
    func keyContent(_ id: UUID, task: String, number: String? = nil) -> AnswerKey {
        let all = pages(of: id).enumerated().map {
            MaterialPage(documentID: id, title: "", number: $0.offset + 1, text: $0.element)
        }
        let readable = all.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var ranked = Tutor.ranked(readable, for: task)
        if let number {
            // Pages that name the task come first.
            let named = readable.filter { !ExamGrading.headings(in: $0.text.components(separatedBy: .newlines), valid: [number]).isEmpty }
            ranked = named + ranked.filter { !named.contains($0) }
        }
        var used = 0
        let chosen = (ranked.isEmpty ? readable : ranked).filter {
            guard used + $0.text.count <= 12_000 else { return false }
            used += $0.text.count
            return true
        }
        let pictured = readable.isEmpty ? Array(all.prefix(2)) : Array(chosen.prefix(2))
        return AnswerKey(text: chosen.sorted { $0.number < $1.number }.map { "Page \($0.number):\n\($0.text)" }.joined(separator: "\n\n"),
                         pages: pictured.map { (file(for: id), $0.number) })
    }

    func solutionImages(_ files: [URL], solution: String) async throws -> [Data] {
        let images = await Task.detached { Array(files.flatMap { SolutionImages.jpegs(from: $0) }.prefix(SolutionImages.limit)) }.value
        if !files.isEmpty, images.isEmpty { throw CoachError.unreadableAttachment }
        return images
    }

    func verdict(courseKey: String, task: String, solution: String, images: [Data],
                 taskImages: (file: URL, pages: [Int])? = nil, key: AnswerKey?, maxPoints: Double?,
                 model: ClaudeModel) async throws -> Grading {
        let keyPages = key?.pages ?? []
        let keyImages = await Task.detached { keyPages.compactMap { PageImage.jpeg(of: $0.file, page: $0.number) } }.value
        let examImages = await Task.detached {
            (taskImages?.pages ?? []).compactMap { PageImage.jpeg(of: taskImages!.file, page: $0) }
        }.value
        // Old exams are left out of the material, so that the task is not sent twice.
        let exams = Set(documents(for: courseKey).filter { $0.kind == .exam }.map(\.id))
        let material = Tutor.selection(from: materialPages(for: courseKey, excluding: exams).pages, for: task).text
            .map(\.text).joined(separator: "\n")
        let prompt = Grader.prompt(task: task, solution: solution, answerKey: key?.text, maxPoints: maxPoints,
                                   topics: topicNames(for: courseKey), material: String(material.prefix(6_000)))
        var blocks: [ClaudeCLI.Block] = [.text(prompt)]
        if !examImages.isEmpty { blocks += [.text("Images of the exam pages with the task:")] + examImages.map { .jpeg($0) } }
        if !keyImages.isEmpty { blocks += [.text("Images of the answer key:")] + keyImages.map { .jpeg($0) } }
        if !images.isEmpty { blocks += [.text("Images of the student's solution:")] + images.map { .jpeg($0) } }
        let reply = try await ask(blocks, Grader.system, model)
        let usedKey = key.map { !$0.text.isEmpty || !keyImages.isEmpty } ?? false
        guard var result = Grader.grading(from: reply, task: task, maxPoints: maxPoints, usedAnswerKey: usedKey)
        else { throw CoachError.unconfirmed }
        result.keyWasGenerated = key?.generated
        return result
    }

    func makePractice(courseKey: String, count: Int, model: ClaudeModel) async {
        await perform(courseKey, "practice") {
            let exams = analysedExams(for: courseKey)
            let topics = ExamAnalysis.topics(in: exams).prefix(8).map { (name: $0.name, points: $0.averagePoints) }
            let examples = exams.flatMap(\.tasks).prefix(12).map(\.quote)
            let material = excerpt(courseKey, about: topics.map(\.name).joined(separator: " ")).text
            if material.isEmpty, exams.isEmpty { throw CoachError.noText }
            let prompt = Practice.prompt(topics: topics, count: count, examples: examples, material: material)
            let tasks = Practice.tasks(from: try await ask([.text(prompt)], Practice.system, model))
            guard !tasks.isEmpty else { throw CoachError.unconfirmed }
            update(courseKey) { $0.practice = tasks }
        }
    }

    func gradePractice(courseKey: String, task id: UUID, answer: String, files: [URL], model: ClaudeModel) async {
        await perform(courseKey, "practice") {
            guard let task = study(courseKey).practice.first(where: { $0.id == id }) else { return }
            // A reference whose own arithmetic failed is not handed to the grader.
            let key = task.confirmed == false ? nil : AnswerKey(text: task.solution, generated: true)
            let images = try await solutionImages(files, solution: answer)
            var result = try await verdict(courseKey: courseKey, task: task.text, solution: answer, images: images,
                                           key: key, maxPoints: task.points > 0 ? task.points : nil, model: model)
            result.attachmentsWereCut = SolutionImages.exceedsLimit(files)
            if !task.topic.isEmpty { result.topic = task.topic }
            update(courseKey) {
                guard let index = $0.practice.firstIndex(where: { $0.id == id }) else { return }
                $0.practice[index].answer = answer
                $0.practice[index].grading = result
                $0.record(topic: task.topic, score: result.score)
                $0.remember(result, task: task.text)
            }
        }
    }

    func startOral(courseKey: String, topic: String, model: ClaudeModel) async {
        await perform(courseKey, "oral") {
            let session = OralSession(topic: topic, turns: [])
            let prompt = Oral.prompt(session: session, material: excerpt(courseKey, about: topic).text)
            guard let question = Oral.reply(try await ask([.text(prompt)], Oral.system, model)).question
            else { throw CoachError.unconfirmed }
            update(courseKey) { $0.oral = OralSession(topic: topic, turns: [OralTurn(question: question)]) }
        }
    }

    func answerOral(courseKey: String, answer: String, model: ClaudeModel) async {
        await perform(courseKey, "oral") {
            guard var session = study(courseKey).oral, !session.turns.isEmpty else { return }
            session.turns[session.turns.count - 1].answer = answer
            let prompt = Oral.prompt(session: session, material: excerpt(courseKey, about: session.topic).text)
            let reply = Oral.reply(try await ask([.text(prompt)], Oral.system, model))
            guard let score = reply.score else { throw CoachError.unconfirmed }
            session.turns[session.turns.count - 1].verdict = reply.verdict
            session.turns[session.turns.count - 1].feedback = reply.feedback
            let asked = session.turns[session.turns.count - 1].question
            if session.turns.count < OralSession.questionLimit, let question = reply.question {
                session.turns.append(OralTurn(question: question))
            }
            update(courseKey) {
                $0.oral = session
                $0.record(topic: session.topic, score: score)
                if score < 1 { $0.remember(mistake: asked, answer: reply.feedback ?? "", topic: session.topic) }
            }
        }
    }

    /// Material for cards and the map: without old exams when there is something else, and never empty.
    func factMaterial(_ courseKey: String, about query: String)
        -> (text: String, pages: [MaterialPage], documents: [UUID], total: Int) {
        let exams = Set(documents(for: courseKey).filter { $0.kind == .exam }.map(\.id))
        var material = materialPages(for: courseKey, excluding: exams)
        if material.pages.allSatisfy({ $0.text.isEmpty }) { material = materialPages(for: courseKey) }
        let readable = material.pages.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let chosen = Tutor.selection(from: readable, for: query).text
        let text = chosen.map {
            let number = (material.documents.firstIndex(of: $0.documentID) ?? 0) + 1
            return "<page doc=\"\(number)\" file=\"\($0.title)\" page=\"\($0.number)\">\n\($0.text)\n</page>"
        }.joined(separator: "\n")
        return (text, chosen, material.documents, readable.count)
    }

    func makeCards(courseKey: String, topic: String, repeating: Bool = false, model: ClaudeModel) async {
        await perform(courseKey, "cards") {
            // What went worst last time can be taken along.
            let recap = repeating ? study(courseKey).recap(beforeToday: false) : nil
            let material = factMaterial(courseKey, about: ([topic] + (recap?.topics ?? [])).joined(separator: " ")
                .trimmingCharacters(in: .whitespaces))
            guard !material.pages.isEmpty else { throw CoachError.noText }
            if topic.isEmpty, recap == nil, material.pages.count < material.total { throw CoachError.needsTopic }
            let known = topicNames(for: courseKey)
            var extra = ""
            if let recap {
                extra = " Also let about half of the cards repeat what the student found hardest: "
                    + recap.topics.joined(separator: "; ") + "."
                if !recap.missed.isEmpty {
                    extra += " The student got these wrong:\n" + recap.missed.map { "- \($0.prefix(300))" }.joined(separator: "\n") + "\n"
                }
            }
            let prompt = "Write 8 cards\(topic.isEmpty ? "" : " about \(topic)").\(extra) Reuse these topic names in område when they fit: "
                + "\(known.joined(separator: "; "))\n<material>\n\(material.text)\n</material>"
            let reply = try await ask([.text(prompt)], Generation.cardSystem, model)
            var cards = Generation.cards(from: reply, pages: material.pages, documents: material.documents)
            // With repetition the cards are about several topics, and each keeps its own.
            if !topic.isEmpty, recap == nil { cards = cards.map { var card = $0; card.topic = topic; return card } }
            let fronts = Set(study(courseKey).cards.map(\.front))
            cards.removeAll { fronts.contains($0.front) }
            guard !cards.isEmpty else { throw CoachError.unconfirmed }
            update(courseKey) {
                $0.cards += cards
                $0.cardsCoverage = .init(sent: material.pages.count, total: material.total)
            }
        }
    }

    /// The levels of the path: the order saved when the plan was approved, then topics that came later.
    /// The path in order. A cleared level keeps its place. The others are numbered as the plan brings them up,
    /// so that today's levels come next in line.
    func levels(for courseKey: String, exam: Date? = nil, now: Date = .now) -> [String] {
        let names = topicNames(for: courseKey)
        let study = study(courseKey)
        let saved = study.levels.filter { level in names.contains { $0.lowercased() == level.lowercased() } }
        let all = saved + names.filter { name in !saved.contains { $0.lowercased() == name.lowercased() } }
        let coming = (today(courseKey, exam: exam, now: now)?.topics ?? [])
            + plan(for: courseKey, exam: exam, now: now).flatMap(\.topics)
        var place: [String: Int] = [:]
        for (index, topic) in coming.enumerated() where place[topic.lowercased()] == nil { place[topic.lowercased()] = index }
        var waiting = all.enumerated().filter { study.passed[$0.element.lowercased()] == nil }
            .sorted { (place[$0.element.lowercased()] ?? .max, $0.offset) < (place[$1.element.lowercased()] ?? .max, $1.offset) }
            .map(\.element).makeIterator()
        return all.map { study.passed[$0.lowercased()] == nil ? waiting.next() ?? $0 : $0 }
    }

    /// The path follows the plan as it was approved: topics in the order they first come up.
    func saveLevels(_ courseKey: String, exam: Date?) {
        var order: [String] = []
        for topic in plan(for: courseKey, exam: exam).flatMap(\.topics) + study(courseKey).order
            .filter({ topicNames(for: courseKey).contains($0) }) + topicNames(for: courseKey)
        where !order.contains(topic) { order.append(topic) }
        // A cleared level keeps its place, however the rest are laid out.
        let passed = study(courseKey).passed
        var waiting = order.filter { passed[$0.lowercased()] == nil }.makeIterator()
        let current = levels(for: courseKey, exam: exam)
        order = current.compactMap { passed[$0.lowercased()] == nil ? waiting.next() : $0 }
        update(courseKey) { $0.levels = order }
    }

    func isPassed(_ courseKey: String, _ topic: String) -> Bool {
        study(courseKey).passed[topic.lowercased()] != nil
    }

    /// Days until a cleared level is worth doing again.
    static let levelLasts = 14

    /// The level was cleared long enough ago to need refreshing. The setting can turn this off.
    func needsRefresh(_ courseKey: String, _ topic: String, now: Date = .now) -> Bool {
        guard UserDefaults.standard.object(forKey: Self.refreshKey) as? Bool ?? true,
              let passed = study(courseKey).passed[topic.lowercased()] else { return false }
        let calendar = Swedish.calendar
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: passed),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        return days >= Self.levelLasts
    }

    static let refreshKey = "refreshLevels"

    /// Pages about a level's topic, picked as in the chat, so that the course book has its place.
    func levelMaterial(_ courseKey: String, about topic: String) async -> String {
        let all = allPages(documents(for: courseKey))
        let tooBig = all.reduce(0) { $0 + $1.text.count } > Guide.materialLimit
        let extra = tooBig ? await local.searchWords(topic) : ""
        return Tutor.chatSelection(from: all, question: topic, extra: extra, limit: Guide.materialLimit).text
            .map { "<page file=\"\($0.title)\" page=\"\($0.number)\">\n\($0.text)\n</page>" }
            .joined(separator: "\n")
    }

    func startTest(courseKey: String, topic: String, model: ClaudeModel) async {
        tests[courseKey] = LevelTest(topic: topic, questions: [])
        await perform(courseKey, "level") {
            let material = await levelMaterial(courseKey, about: topic)
            let prompt = LevelTest.questionPrompt(topic: topic, material: material,
                                                  steps: study(courseKey).levelPlans[topic.lowercased()]?.steps ?? [])
            guard let questions = LevelTest.questions(from: try await ask([.text(prompt)], LevelTest.system, model))
            else { throw CoachError.unconfirmed }
            tests[courseKey] = LevelTest(topic: topic, questions: questions)
        }
    }

    func gradeTest(courseKey: String, answers: [String], exam: Date? = nil, seconds: Int = 0,
                   model: ClaudeModel) async {
        await perform(courseKey, "level") {
            guard var test = tests[courseKey], test.results == nil, answers.count == test.questions.count else { return }
            let material = await levelMaterial(courseKey, about: test.topic)
            let prompt = LevelTest.gradingPrompt(topic: test.topic, questions: test.questions, answers: answers,
                                                 sure: test.sure, material: material)
            let reply = try await ask([.text(prompt)], LevelTest.system, model)
            guard let results = LevelTest.ratings(from: reply, answers: answers) else { throw CoachError.unconfirmed }
            test.results = results
            tests[courseKey] = test
            // The number the level has now is the one it keeps.
            let order = levels(for: courseKey, exam: exam)
            update(courseKey) {
                for (index, result) in results.enumerated() {
                    $0.record(topic: test.topic, score: result.score)
                    if result.rating <= 3 {
                        $0.remember(mistake: test.questions[index], answer: result.feedback, topic: test.topic,
                                    sure: test.sure[index] == .sure && result.rating <= 2)
                    }
                }
                if test.passed {
                    let key = test.topic.lowercased()
                    $0.levels = order
                    $0.passed[key] = .now
                    $0.best[key] = max($0.best[key] ?? 0, test.score ?? 0)
                    $0.levelDays.append(.now)
                    // Shorter than this was only the test.
                    if seconds >= 300 { $0.levelMinutes = Array(($0.levelMinutes + [seconds / 60]).suffix(10)) }
                }
                $0.tested = .now
            }
            if test.passed { meetGoalIfCleared(courseKey, exam: exam) }
        }
    }

    func review(courseKey: String, card id: UUID, _ grade: Flashcard.Grade, exam: Date? = nil) {
        update(courseKey) {
            guard let index = $0.cards.firstIndex(where: { $0.id == id }) else { return }
            $0.cards[index] = $0.cards[index].reviewed(grade, on: .now, exam: exam ?? $0.examDate)
            $0.record(topic: $0.cards[index].topic, score: grade == .good ? 1 : grade == .hard ? 0.5 : 0)
        }
    }

    func makeMap(courseKey: String, model: ClaudeModel) async {
        await perform(courseKey, "map") {
            let material = factMaterial(courseKey, about: topicNames(for: courseKey).joined(separator: " "))
            guard !material.pages.isEmpty else { throw CoachError.noText }
            let reply = try await ask([.text("<material>\n\(material.text)\n</material>")], Generation.mapSystem, model)
            let links = Generation.links(from: reply, pages: material.pages, documents: material.documents)
            guard !links.isEmpty else { throw CoachError.unconfirmed }
            update(courseKey) {
                $0.links = links
                $0.mapCoverage = .init(sent: material.pages.count, total: material.total)
            }
        }
    }

    /// What each topic counts for on the old exams, and how well it goes.
    func weightedTopics(for courseKey: String) -> [PlanTopic] {
        let exams = analysedExams(for: courseKey)
        let analysed = ExamAnalysis.topics(in: exams)
        let events = study(courseKey).events
        return topicNames(for: courseKey).map { name in
            let topic = analysed.first { $0.name.lowercased() == name.lowercased() }
            let weight = topic.map { Double($0.examCount) / Double(max(1, exams.count)) * ($0.averagePoints ?? 1) } ?? 1
            return PlanTopic(name: name, weight: weight, mastery: Mastery.of(name, in: events))
        }
    }

    /// Built from the analysis and the study events, without Claude.
    func plan(for courseKey: String, exam: Date? = nil, now: Date = .now,
              adjustments: PlanAdjustments? = nil) -> [PlanDay] {
        let study = study(courseKey)
        guard let exam = exam ?? study.examDate else { return [] }
        // Read also when the answer is saved, so that a view still hears when any of it changes.
        _ = (documents.count, activeCourses.count)
        // Nothing in a plan depends on the time of day, only on the date.
        let key = PlanKey(course: courseKey, exam: exam, day: Swedish.calendar.startOfDay(for: now))
        if adjustments == nil, let saved = planCache[key] { return saved }
        let made = makePlan(courseKey, study: study, exam: exam, now: now, adjustments: adjustments)
        if adjustments == nil { planCache[key] = made }
        return made
    }

    private func makePlan(_ courseKey: String, study: CourseStudy, exam: Date, now: Date,
                          adjustments: PlanAdjustments?) -> [PlanDay] {
        let topics = weightedTopics(for: courseKey)
        // The order leads to what is left. A cleared topic would otherwise come first again every day.
        let order = study.order.filter { study.passed[$0.lowercased()] == nil }
        let today = Swedish.calendar.startOfDay(for: now)
        let repeated = study.days.filter { $0.done && $0.date < today }.flatMap(\.topics)
            .filter { study.passed[$0.lowercased()] != nil }
        return StudyPlan.make(topics: topics, from: now, exam: exam, minutesPerDay: study.levelsPerDay * StudyPlan.minutesPerSession,
                              adjustments: adjustments ?? study.plan, calendar: Swedish.calendar, order: order,
                              open: topics.count { study.passed[$0.name.lowercased()] == nil },
                              uncleared: Set(topics.map(\.name).filter { study.passed[$0.lowercased()] == nil }),
                              seen: Dictionary(repeated.map { ($0, 1) }, uniquingKeysWith: +),
                              finished: Set(topics.map(\.name).filter { study.passed[$0.lowercased()].map { $0 < today } == true }),
                              limit: { self.share(of: courseKey, on: $0) })
    }

    static let usualCap = 6

    var dayCap: Int {
        get { study(Self.gameKey).dayCap ?? Self.usualCap }
        set { update(Self.gameKey) { $0.dayCap = newValue } }
    }

    /// What one course gets of the day's levels when the courses together want more than the cap. They are dealt
    /// out one at a time, so that every course gets something before any gets much.
    func share(of courseKey: String, on date: Date) -> Int? {
        guard activeCourses.contains(courseKey) else { return nil }
        let weekday = Swedish.calendar.component(.weekday, from: date)
        let sharing = activeCourses.filter { key in
            // A course without material has nothing to take a share for.
            guard !topicNames(for: key).isEmpty else { return false }
            let plan = study(key).plan
            return !plan.restDates.contains(date)
                && (!plan.restWeekdays.contains(weekday) || plan.studyDates?.contains(date) == true)
        }
        var given: [String: Int] = [:]
        var left = dayCap
        while left > 0 {
            let waiting = sharing.filter { given[$0, default: 0] < study($0).levelsPerDay }
            guard !waiting.isEmpty else { break }
            for key in waiting.prefix(left) {
                given[key, default: 0] += 1
                left -= 1
            }
        }
        // Never nothing: a course that is studied that day has at least one level.
        return max(1, given[courseKey] ?? 1)
    }

    /// Every change of a plan and of how much goes through here, so that there is one history to take back from.
    func changePlan(_ courseKey: String, to adjustments: PlanAdjustments, levels: Int? = nil) {
        update(courseKey) {
            $0.planUndo = Array(($0.planUndo + [$0.plan]).suffix(20))
            $0.levelUndo = Array(($0.levelUndo + [$0.levelsPerDay]).suffix(20))
            $0.plan = adjustments
            if let levels { $0.levelsPerDay = min(PlanTalk.most, max(1, levels)) }
        }
    }

    func undoPlan(_ courseKey: String) {
        update(courseKey) {
            guard let last = $0.planUndo.popLast() else { return }
            $0.plan = last
            if let levels = $0.levelUndo.popLast() { $0.levelsPerDay = levels }
        }
    }

    /// Back to the worked out plan. It can be undone like any other change.
    func resetPlan(_ courseKey: String) {
        changePlan(courseKey, to: PlanAdjustments())
    }

    /// Sends the wish, the topics and the plan, nothing else. Nil when the request failed.
    func planCommands(courseKey: String, wish: String, exam: Date, model: ClaudeModel) async -> [PlanCommand]? {
        let study = study(courseKey)
        let names = topicNames(for: courseKey)
        let days = plan(for: courseKey, exam: exam)
        var commands: [PlanCommand]?
        await perform(courseKey, "planchange") {
            let prompt = PlanAdvice.prompt(wish: wish, topics: names.map { ($0, Mastery.of($0, in: study.events)) },
                                           days: days, now: .now)
            let reply = try await ask([.text(prompt)], PlanAdvice.system, model)
            commands = PlanAdvice.commands(from: reply, topics: names, days: days)
        }
        return commands
    }
}
