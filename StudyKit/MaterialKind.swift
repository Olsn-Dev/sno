import Foundation

/// What an uploaded file is. Old exams feed the exam analysis, and notes may contain the student's own mistakes.
enum MaterialKind: String, CaseIterable, Sendable {
    case exam, notes, other

    var title: LocalizedStringResource {
        switch self {
        case .exam: "Gamla tentor"
        case .notes: "Anteckningar"
        case .other: "Övrigt"
        }
    }

    /// A guess from the file name, for dropped files and files added before there were kinds.
    static func guess(from title: String) -> MaterialKind {
        let name = title.precomposedStringWithCanonicalMapping.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        // Answer keys first: "facit tenta" is not an exam to count.
        if has("facit", "lösning", "losning", "solution") { return .other }
        if has("tenta", "dugga", "exam") { return .exam }
        if has("anteckn", "föreläsning", "lecture", "notes") { return .notes }
        return .other
    }
}
