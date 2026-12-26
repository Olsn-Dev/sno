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

    /// Built from nothing rather than filtered, so no API key, token or endpoint override can leak in.
    static func environment(from parent: [String: String]) -> [String: String] {
        var environment = ["PATH": "/usr/bin:/bin"]
        for key in ["HOME", "USER", "TMPDIR", "LANG"] {
            environment[key] = parent[key]
        }
        return environment
    }

    /// No tools, no MCP servers, no user or project settings and no saved session.
    /// `--bare` must never be added: it ignores the subscription login.
    static func arguments(prompt: String, model: ClaudeModel) -> [String] {
        ["-p", prompt,
         "--model", model.rawValue,
         "--output-format", "stream-json", "--verbose",
         "--tools", "",
         "--strict-mcp-config",
         "--setting-sources", "",
         "--disable-slash-commands",
         "--no-session-persistence",
         "--system-prompt", "You are Clåde, a study tutor. Answer briefly."]
    }

    static func checkAuth(_ data: Data) throws {
        guard let status = try? JSONDecoder().decode(AuthStatus.self, from: data), status.loggedIn else {
            throw Failure.notLoggedIn
        }
        guard status.authMethod == "claude.ai" else { throw Failure.notSubscription(status.authMethod) }
    }

    /// Reads the answer from `stream-json` output and verifies how the session was set up.
    static func answer(fromStream output: String) throws -> String {
        var verified = false
        for line in output.split(separator: "\n") {
            guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if event["type"] as? String == "system", event["subtype"] as? String == "init" {
                let source = event["apiKeySource"] as? String ?? "unknown"
                guard source == "none" else { throw Failure.notSubscription(source) }
                let tools = event["tools"] as? [Any] ?? []
                let servers = event["mcp_servers"] as? [Any] ?? []
                guard tools.isEmpty, servers.isEmpty else { throw Failure.unsafeSession("tools") }
                verified = true
            }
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

    /// Runs in an empty folder so Claude Code picks up no project files.
    private func run(_ arguments: [String]) async throws -> Data {
        let executable = executable
        return try await Task.detached {
            let folder = URL.temporaryDirectory.appending(path: "Clade-\(UUID().uuidString)",
                                                          directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }

            let process = Process()
            let output = Pipe()
            process.executableURL = executable
            process.arguments = arguments
            process.environment = Self.environment(from: ProcessInfo.processInfo.environment)
            process.currentDirectoryURL = folder
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()

            let timeout = DispatchWorkItem { process.terminate() }
            DispatchQueue.global().asyncAfter(deadline: .now() + 90, execute: timeout)
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            timeout.cancel()
            return data
        }.value
    }
}
