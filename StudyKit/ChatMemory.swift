import Foundation

/// How much of the chat Snø remembers, chosen in the chat. More of it uses more of the limit with every question.
/// The names are a friendly joke between neighbours.
enum ChatMemory: String, CaseIterable, Identifiable, Sendable {
    case danish = "dansk", swedish = "svensk", norwegian = "norsk"

    static let key = "chatMemory"
    static let standard = ChatMemory.swedish
    static var current: ChatMemory { UserDefaults.standard.string(forKey: key).flatMap(ChatMemory.init) ?? standard }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .danish: String(localized: "Dansk")
        case .swedish: String(localized: "Svensk")
        case .norwegian: String(localized: "Norsk")
        }
    }

    /// How many of the last exchanges go along. Guided learning counts attempts and needs more.
    func limit(guided: Bool) -> Int {
        switch self {
        case .danish: guided ? 8 : 2
        case .swedish: guided ? 16 : 8
        case .norwegian: guided ? 40 : 24
        }
    }

    func detail(guided: Bool) -> String {
        let count = limit(guided: guided)
        return switch self {
        case .danish: String(localized: "Minns minst: de \(count) senaste svaren. Snålast med din gräns.")
        case .swedish: String(localized: "Lagom: de \(count) senaste svaren.")
        case .norwegian: String(localized: "Minns mest: de \(count) senaste svaren. Använder mest av din gräns.")
        }
    }
}
