import Foundation

/// Finds assignments and their dates in the lines read from a screenshot, such as a list in Canvas. What it
/// finds is only a proposal: the student checks titles and dates before anything is added.
enum TaskScan {
    private static let noise = ["förfallodatum", "förfaller", "inlämningsdatum", "deadline", "due date", "due",
                                "tillgänglig", "available", "poäng", "uppgifter", "kommande",
                                "points", "assignments", "upcoming"]

    static func tasks(in lines: [CourseScan.Line], now: Date = .now) -> [TaskText] {
        let sorted = lines.sorted { $0.y < $1.y }
        var found: [TaskText] = []
        /// A deadline a little way back is this year's, not next year's.
        func read(_ text: String) -> TaskText { // "Due" only labels the date in such a list, and is removed with the other labels.
            TaskText.read(text, now: now, pastDays: 90, markHandIn: false) }
        for (index, line) in sorted.enumerated() {
            // "Available until" is not the deadline, so that part of the line is left out.
            let parts = line.text.split(separator: "|").map(String.init).filter {
                !$0.localizedCaseInsensitiveContains("tillgänglig") && !$0.localizedCaseInsensitiveContains("available")
            }
            guard let dated = parts.first(where: { read($0).dated }) else { continue }
            var task = read(dated)
            var title = cleaned(task.title)
            if title == nil {
                title = sorted[..<index].reversed().lazy
                    .filter { abs($0.x - line.x) < 0.1 && line.y - $0.y < 0.1 && !read($0.text).dated }
                    .compactMap { cleaned($0.text) }.first
            }
            guard let title, !found.contains(where: { $0.title == title && $0.due == task.due }) else { continue }
            task.title = title
            found.append(task)
        }
        return found
    }

    /// The text without the words that only label a date or points. Nil when nothing is left to name a task.
    private static func cleaned(_ text: String) -> String? {
        var rest = text.replacingOccurrences(of: "[-–\\d]*/\\d+ *(p|poäng|pts)\\b", with: "", options: .regularExpression)
        for word in noise {
            rest = rest.replacingOccurrences(of: "(?<!\\p{L})\(word)(?!\\p{L}):?", with: "",
                                             options: [.regularExpression, .caseInsensitive])
        }
        rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;-–|·•"))
        return rest.count(where: \.isLetter) >= 3 ? rest : nil
    }
}
