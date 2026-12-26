import SwiftUI

/// The models the user can pick. Sonnet is the default; Opus asks for confirmation first.
enum ClaudeModel: String, CaseIterable, Identifiable, Sendable {
    case haiku = "claude-haiku-5-5"
    case sonnet = "claude-sonnet-5-6"
    case opus = "claude-opus-5-6"

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .haiku: "Haiku 5.5 (snabbast)"
        case .sonnet: "Sonnet 5.6 (rekommenderat)"
        case .opus: "Opus 5.6"
        }
    }
}
