import Foundation

/// What an uploaded file is. Old exams feed the exam analysis, and notes may contain the student's own mistakes.
enum MaterialKind: String, CaseIterable, Sendable {
    case exam, book, notes, other

    var title: LocalizedStringResource {
        switch self {
        case .exam: "Gamla tentor"
        case .book: "Kursbok"
        case .notes: "Anteckningar"
        case .other: "Övrigt"
        }
    }

    static func namesAnswerKey(_ title: String) -> Bool {
        let name = title.precomposedStringWithCanonicalMapping.lowercased()
        return ["facit", "lösning", "losning", "solution", "answer key", "answers"].contains { name.contains($0) }
    }

    static func readsLikeExam(_ firstPage: String) -> Bool {
        let start = String(firstPage.prefix(600)).precomposedStringWithCanonicalMapping.lowercased()
        return !namesAnswerKey(start) && ["tentamen", "tentaskrivning", "dugga i ", "examination", "final exam", "midterm", "written exam"].contains { start.contains($0) }
    }

    /// A guess from the file name, for dropped files and files added before there were kinds.
    static func guess(from title: String) -> MaterialKind {
        let name = title.precomposedStringWithCanonicalMapping.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        // Answer keys first: "facit tenta" is not an exam to count.
        if namesAnswerKey(title) { return .other }
        if has("tenta", "dugga", "exam") { return .exam }
        if has("anteckn", "föreläsning", "lecture", "notes") { return .notes }
        return .other
    }
}
