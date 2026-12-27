import Foundation
import os

/// Runs the user's own Antigravity CLI (`agy`). Snø never handles an API key or a login.
///
/// `agy` is an agent that can run commands and write files, and it has no switch that turns this off. These
/// hold it to text: an agent of Snø's own without the default tools, a hook that denies every tool call, deny
/// rules, and stopping the program at the first thing that is not part of an answer.
///
/// Snø talks to it with the Agent Client Protocol (`agy acp`), which also takes pictures. Everything `agy`
/// saves goes into a temporary folder that is removed after the answer. The login is in the Keychain.
struct AntigravityCLI: Sendable {
    enum Failure: Error, Equatable {
        case notInstalled
        case notLoggedIn
        case unsafeSession
        case noAnswer
        /// Antigravity would not take the model asked for.
        case modelRefused
    }

    struct Model: Equatable, Identifiable, Sendable {
        let id: String
        let name: String
    }

    static let modelKey = "antigravityModel"
    static let agent = "sno-text"
    /// Antigravity's own web search, the one tool that may be let through.
    static let webTool = "search_web"

    /// What Snø uses until something else is chosen. Antigravity's own default is heavier than needed.
    static let defaultModel = "gemini-helium-medium"

    /// Empty for Antigravity's own default.
    static var preferredModel: String { UserDefaults.standard.string(forKey: modelKey) ?? defaultModel }

    /// An account without the default model still gets an answer. A model the student chose is never swapped.
    static func answer<Value>(_ ask: (String) async throws -> Value) async throws -> Value {
        let model = preferredModel
        do {
            return try await ask(model)
        } catch Failure.modelRefused where UserDefaults.standard.object(forKey: modelKey) == nil {
            return try await ask("")
        }
    }

    var executable: URL

    static func locate(home: URL = .homeDirectory) throws -> AntigravityCLI {
        let candidates = [home.appending(path: ".local/bin/agy"),
                          URL(filePath: "/opt/homebrew/bin/agy"),
                          URL(filePath: "/usr/local/bin/agy")]
        guard let found = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }) else {
            throw Failure.notInstalled
        }
        return AntigravityCLI(executable: found)
    }

    /// Where `agy` keeps everything, inside the folder of one answer.
    static let data = ".gemini-data"

    /// The agent, the hook and the deny rules. Nothing in the student's own Antigravity settings is changed.
    static func files(system: String, web: Bool = false) -> [String: String] {
        let definition = """
            ---
            name: \(agent)
            description: Text answers for Snø.
            mainAgent: true
            subagent: false
            excludeDefaultComponents: true\(web ? "\ntools: [\(webTool)]" : "")
            ---
            \(system)

            """
        // For a web search the call is let through only when the tool's own name, which comes last in the call, is
        // exactly the search tool's. Anything else, also a changed format, is denied.
        let deny = #"echo '{"decision":"deny","reason":"No tools in Snø"}'"#
        let command = web
            ? #"if grep -qF '"name":"search_web"},"transcriptPath":"'; then echo '{"decision":"allow"}'; else \#(deny); fi"#
            : "cat >/dev/null; \(deny)"
        let hooks: [String: Any] = ["sno-no-tools": ["PreToolUse": [["matcher": "*", "hooks": [["type": "command", "command": command]]]]]]
        let hook = (try? JSONSerialization.data(withJSONObject: hooks, options: [.sortedKeys, .withoutEscapingSlashes]))
            .map { String(decoding: $0, as: UTF8.self) } ?? ""
        // These do not cover web search. The hook and the stop do, and the agent is only given that tool when asked to.
        let settings = #"{"toolPermission":"strict","permissions":{"deny":["read_file(*)","write_file(*)","read_url(*)","execute_url(*)","download_url(*)","command(*)","mcp(*)"]}}"#
        return [".agents/agents/\(agent)/agent.md": definition, ".agents/hooks.json": hook,
                "\(data)/antigravity-cli/settings.json": settings]
    }

    /// `--dangerously-skip-permissions` must never be added.
    static func arguments(folder: URL) -> [String] {
        // An agent `agy` cannot find is silently replaced by its default one, so the name must match the file.
        ["acp", "--agent", agent, "--gemini-dir", folder.appending(path: data).path]
    }

    func converse(_ blocks: [ClaudeCLI.Block], system: String, model: String, web: Bool = false) async throws -> String {
        let folder = try CLIProcess.folder(with: Self.files(system: system, web: web))
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = OSAllocatedUnfairLock(initialState: ACPSession(folder: folder.path, model: model, blocks: blocks, web: web))
        try await CLIProcess.talk(executable, Self.arguments(folder: folder), in: folder,
                                  opening: try ACPSession.opening()) { event in
            // Sent out of the lock as data, which may cross threads.
            let line = try JSONSerialization.data(withJSONObject: event)
            return try session.withLock { try $0.receive(line) }
        }
        guard let answer = session.withLock({ $0.answer }) else { throw Failure.noAnswer }
        return answer
    }

    /// One model to a line: id, a tab and the name. Other lines are messages and are left out.
    static func models(from output: String) -> [Model] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t")
            guard parts.count == 2, !parts[0].contains(" ") else { return nil }
            return Model(id: String(parts[0]), name: String(parts[1]))
        }
    }

    func models() async throws -> [Model] {
        Self.models(from: String(decoding: try await CLIProcess.run(executable, ["models"]), as: UTF8.self))
    }

    /// The weekly limit, as much of it as is used. Nil when the report is not understood.
    static func weeklyLimit(from data: Data) -> ClaudeUsage.Limit? {
        struct Report: Decodable {
            struct Command: Decodable { let data: Body }
            struct Body: Decodable { let groups: [Group] }
            struct Group: Decodable { let buckets: [Bucket] }
            struct Bucket: Decodable {
                let window: String
                let remaining_fraction: Double
                let reset_time: String?
            }
            let command: Command
        }
        guard let report = try? JSONDecoder().decode(Report.self, from: data),
              let bucket = report.command.data.groups.flatMap(\.buckets).first(where: { $0.window == "weekly" })
        else { return nil }
        return ClaudeUsage.Limit(percent: Int(((1 - bucket.remaining_fraction) * 100).rounded()),
                                 resets: bucket.reset_time.flatMap { try? Date($0, strategy: .iso8601) })
    }

    func usage() async throws -> ClaudeUsage {
        let data = try await CLIProcess.run(executable, ["usage", "--output-format", "json"])
        return ClaudeUsage(session: nil, week: Self.weeklyLimit(from: data))
    }
}
