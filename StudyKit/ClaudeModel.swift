import SwiftUI

/// Haiku is used automatically for the lightest tasks. For everything else the user picks Sonnet or Opus.
enum ClaudeModel: String, CaseIterable, Identifiable, Sendable {
    case haiku = "claude-haiku-5-5"
    case sonnet = "claude-sonnet-5-6"
    case opus = "claude-opus-5-6"

    var id: String { rawValue }

    /// What can be picked in Settings.
    static let choices: [ClaudeModel] = [.sonnet, .opus]

    /// The cheapest model that is good enough for the task.
    static func forTask(_ task: ClaudeTask, preferred: ClaudeModel) -> ClaudeModel {
        switch task {
        case .connectionTest: .haiku
        case .chat, .examAnalysis, .grading, .practice, .oral, .flashcards, .conceptMap, .assistant:
            preferred == .opus ? .opus : .sonnet
        }
    }

    var name: LocalizedStringKey {
        switch self {
        case .haiku: "Haiku 5.5"
        case .sonnet: "Sonnet 5.6 (rekommenderat)"
        case .opus: "Opus 5.6"
        }
    }
}

/// Everything Snø asks Claude to do. A new kind of request has to say here how demanding it is.
enum ClaudeTask: Sendable {
    case connectionTest
    case chat, examAnalysis, grading, practice, oral, flashcards, conceptMap, assistant
}
