import Foundation

/// Runs the user's own Claude Code installation. Snø never handles an API key or a login token.
struct ClaudeCLI: Sendable {
    enum Failure: Error, Equatable {
        case notInstalled
        case notLoggedIn
        /// Claude Code would not be billing the subscription. The `auth status` check stops this before
        /// anything is sent. The check on the answer stream only runs after the prompt has gone out.
        case notSubscription(String)
        case unsafeSession(String)
        case noAnswer
    }

    struct AuthStatus: Decodable, Equatable {
        let loggedIn: Bool
        let authMethod: String
    }

    enum Block: Sendable {
        case text(String)
        case jpeg(Data)
    }

    var executable: URL

    static func locate(home: URL = .homeDirectory) throws -> ClaudeCLI {
        let candidates = [home.appending(path: ".local/bin/claude"),
                          URL(filePath: "/opt/homebrew/bin/claude"),
                          URL(filePath: "/usr/local/bin/claude")]
        guard let found = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }) else {
            throw Failure.notInstalled
        }
        return ClaudeCLI(executable: found)
    }

    static func environment(from parent: [String: String]) -> [String: String] {
        CLIProcess.environment(from: parent)
    }

    /// No tools (web search excepted, see `webArguments`), no MCP servers, no user or project settings and no saved session.
    /// `--bare` must never be added: it ignores the subscription login.
    static func arguments(prompt: String, model: ClaudeModel) -> [String] {
        ["-p", prompt] + flags(model: model, system: "You are Snø, a study tutor. Answer briefly.")
    }

    /// Claude Code tells the model which account is signed in. That has nothing to do with the student's question.
    private static let account = "\n\nYou may see details about the signed in account, such as an e-mail address. "
        + "Never use or mention them, not even when asked what you know about the student."

    static func flags(model: ClaudeModel, system: String, tools: [String] = []) -> [String] {
        ["--model", model.rawValue,
         "--output-format", "stream-json", "--verbose",
         "--tools", tools.joined(separator: ","),
         "--strict-mcp-config",
         "--setting-sources", "",
         "--disable-slash-commands",
         "--no-session-persistence",
         "--system-prompt", system + account]
    }

    /// One user message as a line of `stream-json`, which is how images are sent.
    static func message(_ blocks: [Block]) throws -> Data {
        let content: [[String: Any]] = blocks.map { block in
            switch block {
            case .text(let text): ["type": "text", "text": text]
            case .jpeg(let data):
                ["type": "image",
                 "source": ["type": "base64", "media_type": "image/jpeg", "data": data.base64EncodedString()]]
            }
        }
        var line = try JSONSerialization.data(withJSONObject: [
            "type": "user", "message": ["role": "user", "content": content],
        ])
        line.append(0x0A)
        return line
    }

    static func checkAuth(_ data: Data) throws {
        guard let status = try? JSONDecoder().decode(AuthStatus.self, from: data), status.loggedIn else {
            throw Failure.notLoggedIn
        }
        guard status.authMethod == "claude.ai" else { throw Failure.notSubscription(status.authMethod) }
    }

    /// Reads the answer from `stream-json` output and verifies how the session was set up.
    static func answer(fromStream output: String, tools: [String] = []) throws -> String {
        var verified = false
        for line in output.split(separator: "\n") {
            guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if try checkSession(event, allowing: tools) { verified = true }
            if event["type"] as? String == "result", event["is_error"] as? Bool != true,
               let result = event["result"] as? String {
                guard verified else { throw Failure.unsafeSession("init") }
                return result
            }
        }
        throw Failure.noAnswer
    }

    /// `/usage` is answered locally by Claude Code and uses none of the limits.
    static let usageArguments = ["-p", "/usage", "--output-format", "json", "--tools", "",
                                 "--strict-mcp-config", "--setting-sources", "", "--no-session-persistence"]

    /// True for a correct `init` event, false for other events, and an error for a session set up wrongly.
    static func checkSession(_ event: [String: Any], allowing allowed: [String] = []) throws -> Bool {
        guard event["type"] as? String == "system", event["subtype"] as? String == "init" else { return false }
        let source = event["apiKeySource"] as? String ?? "unknown"
        guard source == "none" else { throw Failure.notSubscription(source) }
        let tools = event["tools"] as? [Any] ?? []
        let servers = event["mcp_servers"] as? [Any] ?? []
        guard tools.allSatisfy({ ($0 as? String).map(allowed.contains) == true }), servers.isEmpty else {
            throw Failure.unsafeSession("tools")
        }
        return true
    }

    func converse(_ blocks: [Block], system: String, model: ClaudeModel) async throws -> String {
        try Self.checkAuth(try await run(["auth", "status"]))
        let arguments = ["-p", "--input-format", "stream-json"] + Self.flags(model: model, system: system)
        let output = try await run(arguments, input: try Self.message(blocks))
        return try Self.answer(fromStream: String(decoding: output, as: UTF8.self))
    }

    /// The one time Claude gets a tool: searching the web, with a question and nothing of the course material.
    static let webTools = ["WebSearch"]

    static func webArguments(prompt: String, system: String, model: ClaudeModel) -> [String] {
        ["-p", prompt] + flags(model: model, system: system, tools: webTools) + ["--allowedTools", "WebSearch"]
    }

    func searchWeb(_ prompt: String, system: String, model: ClaudeModel) async throws -> WebAnswer {
        try Self.checkAuth(try await run(["auth", "status"]))
        let output = try await run(Self.webArguments(prompt: prompt, system: system, model: model), tools: Self.webTools)
        let text = String(decoding: output, as: UTF8.self)
        let answer = try Self.answer(fromStream: text, tools: Self.webTools)
        // Only addresses the search really returned are offered as links.
        let found = Set(Self.searchResults(in: text).flatMap(WebAnswer.links))
        return WebAnswer(text: answer, links: WebAnswer.links(in: answer).filter(found.contains))
    }

    /// The text of every tool result in the stream.
    static func searchResults(in output: String) -> [String] {
        output.split(separator: "\n").flatMap { line -> [String] in
            guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  event["type"] as? String == "user",
                  let content = (event["message"] as? [String: Any])?["content"] as? [[String: Any]] else { return [] }
            return content.compactMap { $0["type"] as? String == "tool_result" ? $0["content"] as? String : nil }
        }
    }

    func ask(_ prompt: String, model: ClaudeModel) async throws -> String {
        try Self.checkAuth(try await run(["auth", "status"]))
        let output = try await run(Self.arguments(prompt: prompt, model: model))
        return try Self.answer(fromStream: String(decoding: output, as: UTF8.self))
    }

    func usage() async throws -> ClaudeUsage {
        try Self.checkAuth(try await run(["auth", "status"]))
        struct Report: Decodable { let result: String }
        guard let report = try? JSONDecoder().decode(Report.self, from: try await run(Self.usageArguments)) else {
            throw Failure.noAnswer
        }
        return ClaudeUsage.parse(report.result)
    }

    /// Runs in an empty folder so Claude Code picks up no project files. Stops at once if the session it
    /// reports is not the expected one.
    private func run(_ arguments: [String], input: Data? = nil, tools: [String] = []) async throws -> Data {
        try await CLIProcess.run(executable, arguments, input: input) { _ = try Self.checkSession($0, allowing: tools) }
    }
}
