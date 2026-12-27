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

/// An answer looked up on the web, with the addresses it gives.
struct WebAnswer: Equatable, Sendable {
    var text: String
    var links: [URL]

    /// Where Gemini's search sends its links. They cannot be checked against the results, so no other host is offered.
    static let geminiHost = "vertexaisearch.cloud.google.com"

    static func fromGemini(_ text: String) -> WebAnswer {
        let found = links(in: text)
        // The long redirect addresses say nothing to a reader, so they are only kept as links.
        let redirects = found.filter { $0.host() == geminiHost }.map(\.absoluteString)
        // What stood around an address goes with it: a markdown link keeps its words, and no dash is left dangling.
        let lines = text.components(separatedBy: "\n").map { line in
            var clean = line
            for address in redirects where clean.contains(address) {
                let escaped = NSRegularExpression.escapedPattern(for: address)
                clean = clean.replacingOccurrences(of: "\\[([^\\]]*)\\]\\(\(escaped)\\)", with: "$1",
                                                   options: .regularExpression)
                clean = clean.replacingOccurrences(of: "[(<]?\(escaped)[)>]?", with: "", options: .regularExpression)
            }
            guard clean != line else { return line }
            return clean.replacingOccurrences(of: "[ \\t]*[—–:-]*[ \\t]*$", with: "", options: .regularExpression)
        }
        return WebAnswer(text: lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines),
                         links: found.filter { $0.host() == geminiHost })
    }

    static func links(in text: String) -> [URL] {
        var seen: Set<URL> = []
        return text.matches(of: /https:\/\/[^\s"'<>()\[\]{}\\]+/).compactMap { match in
            URL(string: String(match.0).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:*`")))
        }
        .filter { seen.insert($0).inserted }
    }
}

/// The one way from a feature to whichever AI is picked. `model` only matters to Claude.
enum AI {
    static func converse(_ blocks: [ClaudeCLI.Block], system: String, model: ClaudeModel) async throws -> String {
        switch AIProvider.current {
        case .claude:
            try await ClaudeCLI.locate().converse(blocks, system: system, model: model)
        case .antigravity:
            try await AntigravityCLI.answer {
                try await AntigravityCLI.locate().converse(blocks, system: system, model: $0)
            }
        }
    }

    /// Looks a question up on the web. Only the question and the course's name are sent.
    static func searchWeb(_ prompt: String, system: String, model: ClaudeModel) async throws -> WebAnswer {
        switch AIProvider.current {
        case .claude:
            return try await ClaudeCLI.locate().searchWeb(prompt, system: system, model: model)
        case .antigravity:
            let text = try await AntigravityCLI.answer {
                try await AntigravityCLI.locate().converse([.text(prompt)], system: system, model: $0, web: true)
            }
            return WebAnswer.fromGemini(text)
        }
    }
}
