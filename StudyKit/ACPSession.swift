import Foundation

/// One question over the Agent Client Protocol: which message to send after each one received. Lines of JSON
/// go in and come out, so that it can be tested without a program.
struct ACPSession: Sendable {
    private enum Request: Int { case initialize = 1, newSession, model, prompt }

    /// Updates that are part of an answer. Any other kind, a tool call above all, ends the session.
    private static let harmless: Set<String> = [
        "agent_message_chunk", "agent_thought_chunk", "available_commands_update", "config_option_update",
        "session_info_update", "usage_update",
    ]

    let folder: String
    /// Empty for Antigravity's own default.
    let model: String
    let blocks: [ClaudeCLI.Block]
    /// Whether searching the web is allowed. No other tool ever is.
    var web = false
    private var sessionID = ""
    private var text = ""
    /// Set only when the whole answer has arrived.
    private(set) var answer: String?

    init(folder: String, model: String, blocks: [ClaudeCLI.Block], web: Bool = false) {
        self.web = web
        self.folder = folder
        self.model = model
        self.blocks = blocks
    }

    static func opening() throws -> Data {
        try line(.initialize, "initialize", ["protocolVersion": 1, "clientCapabilities": [String: Any]()])
    }

    mutating func receive(_ data: Data) throws -> (send: [Data], done: Bool) {
        guard let message = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return ([], false) }
        if let method = message["method"] as? String {
            // A request from `agy` wants a permission, a file or a terminal. Snø gives none of them.
            guard method == "session/update", message["id"] == nil else { throw AntigravityCLI.Failure.unsafeSession }
            let update = (message["params"] as? [String: Any])?["update"] as? [String: Any]
            let search = web && update?["name"] as? String == AntigravityCLI.webTool
                && ["tool_call", "tool_call_update"].contains(update?["sessionUpdate"] as? String)
            guard let kind = update?["sessionUpdate"] as? String, Self.harmless.contains(kind) || search else {
                throw AntigravityCLI.Failure.unsafeSession
            }
            if kind == "agent_message_chunk", let part = (update?["content"] as? [String: Any])?["text"] as? String {
                text += part
            }
            return ([], false)
        }
        guard let request = (message["id"] as? Int).flatMap(Request.init) else { return ([], false) }
        if let error = message["error"] as? [String: Any] {
            if error["message"] as? String == "Authentication required" { throw AntigravityCLI.Failure.notLoggedIn }
            // A model that is no longer offered. Only the default one is swapped, never one the student chose.
            throw request == .model ? AntigravityCLI.Failure.modelRefused : AntigravityCLI.Failure.noAnswer
        }
        guard let result = message["result"] as? [String: Any] else { throw AntigravityCLI.Failure.noAnswer }
        switch request {
        case .initialize:
            return ([try Self.line(.newSession, "session/new", ["cwd": folder, "mcpServers": [Any]()])], false)
        case .newSession:
            guard let id = result["sessionId"] as? String else { throw AntigravityCLI.Failure.noAnswer }
            sessionID = id
            guard !model.isEmpty else { return ([try prompt()], false) }
            return ([try Self.line(.model, "session/set_config_option",
                                   ["sessionId": id, "configId": "model", "value": model])], false)
        case .model:
            return ([try prompt()], false)
        case .prompt:
            // Any other reason means the answer was cut off or refused, and must not look finished.
            let reply = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard result["stopReason"] as? String == "end_turn", !reply.isEmpty else {
                throw AntigravityCLI.Failure.noAnswer
            }
            answer = reply
            return ([], true)
        }
    }

    private func prompt() throws -> Data {
        let content = blocks.map { block -> [String: String] in
            switch block {
            case .text(let text): ["type": "text", "text": text]
            case .jpeg(let data): ["type": "image", "mimeType": "image/jpeg", "data": data.base64EncodedString()]
            }
        }
        return try Self.line(.prompt, "session/prompt", ["sessionId": sessionID, "prompt": content])
    }

    private static func line(_ request: Request, _ method: String, _ params: [String: Any]) throws -> Data {
        var line = try JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "id": request.rawValue, "method": method, "params": params,
        ])
        line.append(0x0A)
        return line
    }
}
