import Foundation
import Vision

/// Finding the task in an exam and in a solution, and adding up a whole exam. All of it is plain code.
enum ExamGrading {
    /// "Uppgift 2", "2." and "2" are the same task.
    static func number(of task: ExamTask) -> String {
        for text in [task.number, task.quote, task.title] {
            if let match = text.firstMatch(of: /\d{1,2}/) { return String(Int(match.0) ?? 0) }
        }
        return ""
    }

    struct Heading: Equatable, Sendable {
        let number: String
        let letter: String?
    }

    /// Task headings in recognised lines. Only numbers the exam has count, so "10 kN" is not task 10.
    static func headings(in lines: [String], valid: Set<String>) -> [Heading] {
        let named = /(?i)^\s*(?:uppgift|fråga|uppg\.?)\s*(\d{1,2})\s*([a-h])?(?![\p{L}\d])/
        // Without the word a letter must be attached or closed, so that "4 b·h²" is not task 4b.
        let attached = /(?i)^\s*(\d{1,2})([a-h])(?![\p{L}\d·*^])/
        let closed = /(?i)^\s*(\d{1,2})\s*([a-h])?\s*\)/
        let dotted = /(?i)^\s*(\d{1,2})\s+([a-h])\s*[\.:]/
        var found: [Heading] = []
        for line in lines {
            let parts: (Substring, Substring?)? = if let match = line.firstMatch(of: named) {
                (match.1, match.2)
            } else if let match = line.firstMatch(of: attached) {
                (match.1, match.2)
            } else if let match = line.firstMatch(of: closed) {
                (match.1, match.2)
            } else if let match = line.firstMatch(of: dotted) {
                (match.1, match.2)
            } else {
                nil
            }
            guard let parts else { continue }
            let heading = Heading(number: String(Int(parts.0) ?? 0), letter: parts.1.map { $0.lowercased() })
            if valid.contains(heading.number), !found.contains(heading) { found.append(heading) }
        }
        return found
    }

    /// Whole exams need every task to have its own number. "A1" and "B1" would be mixed up.
    static func hasClearNumbers(_ tasks: [ExamTask]) -> Bool {
        let numbers = tasks.map(number)
        return !numbers.contains("") && Set(numbers).count == numbers.count
    }

    /// From the task's first page to where the next task starts, counted from 1.
    static func pages(for task: ExamTask, among tasks: [ExamTask], pageCount: Int) -> [Int] {
        let next = tasks.map(\.page).filter { $0 > task.page }.min() ?? pageCount
        let last = max(task.page, min(next, task.page + 3, pageCount))
        return Array(task.page...last)
    }

    /// The points written at a part such as "c)". Nil when the text does not clearly say.
    static func points(forPart letter: String, in text: String) -> Double? {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let isPart = /^\(?[a-h][\).]/
        guard let start = lines.firstIndex(where: { $0.hasPrefix("\(letter))") || $0.hasPrefix("(\(letter))") || $0.hasPrefix("\(letter).") })
        else { return nil }
        for (offset, line) in lines[start...].enumerated() {
            if offset > 0, line.contains(isPart) || line.hasPrefix("uppgift") { break }
            if let match = line.firstMatch(of: /[\(\[]\s*(\d+(?:[.,]\d+)?)\s*p\s*[\)\]]/) {
                return Double(match.1.replacingOccurrences(of: ",", with: "."))
            }
        }
        return nil
    }

    /// The limits for 3, 4 and 5 from a table such as "Poäng <14 14 18 21,5 24".
    static func gradeLimits(in text: String) -> [Double]? {
        let lines = text.components(separatedBy: .newlines)
        guard let header = lines.firstIndex(where: { $0.contains("Betyg") && $0.contains("Underk") }),
              let row = lines[header...].prefix(3).first(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("Poäng") })
        else { return nil }
        return limits(from: row, count: 5).map { Array($0[1...3]) }
    }

    /// Numbers in the order written. Nil unless there are exactly `count` of them and they do not decrease.
    static func limits(from text: String, count: Int = 3) -> [Double]? {
        let numbers = text.replacingOccurrences(of: ",", with: ".").matches(of: /\d+(?:\.\d+)?/).compactMap { Double($0.0) }
        guard numbers.count == count, numbers == numbers.sorted() else { return nil }
        return numbers
    }

    static func grade(for points: Double, limits: [Double]) -> String {
        Array(zip(["3", "4", "5"], limits)).last { points >= $0.1 }?.0 ?? "U"
    }

    /// An answer key with the same date in its name as the exam.
    static func suggestedKey(for exam: StudyDocument, among documents: [StudyDocument]) -> UUID? {
        guard let date = exam.title.firstMatch(of: /\d{4}-?\d{2}-?\d{2}/).map({ $0.0.filter(\.isNumber) }) else { return nil }
        return documents.first { document in
            let name = document.title.precomposedStringWithCanonicalMapping.lowercased()
            return document.id != exam.id && MaterialKind.namesAnswerKey(name)
                && name.filter(\.isNumber).contains(date)
        }?.id
    }
}

/// Reads printed and handwritten text on the Mac. Nothing is sent anywhere.
enum TextReader {
    /// A page of a PDF that has no text of its own. Drawn larger than usual, so that small print is read.
    static func text(of file: URL, page: Int) async -> String {
        let jpeg = await Task.detached {
            PageImage.jpeg(of: file, page: page, within: NSSize(width: 2000, height: 2800))
        }.value
        guard let jpeg else { return "" }
        return await lines(in: jpeg).joined(separator: "\n")
    }

    static func lines(in jpeg: Data) async -> [String] {
        await Task.detached {
            let request = VNRecognizeTextRequest()
            let supported = (try? request.supportedRecognitionLanguages()) ?? []
            request.recognitionLanguages = ["sv-SE", "en-US"].filter(supported.contains)
            try? VNImageRequestHandler(data: jpeg).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        }.value
    }
}

/// One page of the student's solutions and the tasks it belongs to.
struct SolutionPage: Identifiable, Equatable, Sendable {
    let id = UUID()
    let name: String
    let image: Data
    var tasks: Set<String> = []
}

/// How far the grading of one exam has come.
struct ExamAttempt: Codable, Equatable, Sendable {
    struct Result: Codable, Equatable, Sendable {
        /// Nil for a task the student did not solve. Only those count as zero without a grading.
        var grading: Grading?
        /// Tells whether the same pages have already been graded.
        var fingerprint = ""
    }

    var results: [String: Result] = [:]

    /// Nil until every task is settled with points, so that a failure never looks like zero.
    func total(tasks: [String]) -> Double? {
        var sum = 0.0
        for number in tasks {
            guard let result = results[number] else { return nil }
            if let grading = result.grading {
                guard let points = grading.points else { return nil }
                sum += points
            }
        }
        return sum
    }
}
