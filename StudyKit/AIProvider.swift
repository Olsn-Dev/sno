import Foundation

/// Which AI answers. The student picks it in Settings.
enum AIProvider: String, CaseIterable, Identifiable, Sendable {
    case claude, antigravity

    static let key = "aiProvider"

    var id: String { rawValue }

    /// The AI, as named in running text.
    var name: String {
        switch self {
        case .claude: "Claude"
        case .antigravity: "Gemini"
        }
    }

    /// What can be picked in Settings, named after the program that has to be installed.
    var title: String {
        switch self {
        case .claude: "Claude Code"
        case .antigravity: "Antigravity (Gemini)"
        }
    }

    static var current: AIProvider {
        // Tests run inside the app and must not follow the student's choice.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return .claude }
        return UserDefaults.standard.string(forKey: key).flatMap(AIProvider.init) ?? .claude
    }
}

/// The one way from a feature to whichever AI is picked. `model` only matters to Claude.
enum AI {
    static func converse(_ blocks: [ClaudeCLI.Block], system: String, model: ClaudeModel) async throws -> String {
        switch AIProvider.current {
        case .claude:
            try await ClaudeCLI.locate().converse(blocks, system: system, model: model)
        case .antigravity:
            try await AntigravityCLI.locate().converse(blocks, system: system, model: AntigravityCLI.preferredModel)
        }
    }
}
