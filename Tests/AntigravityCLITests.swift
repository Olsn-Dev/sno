import Foundation
import Testing
@testable import Sno

@Suite struct AntigravityCLITests {
    private func json(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func result(_ id: Int, _ body: String) -> Data {
        Data(#"{"jsonrpc":"2.0","id":\#(id),"result":\#(body)}"#.utf8)
    }

    private func update(_ kind: String, text: String = "") -> Data {
        Data(#"{"jsonrpc":"2.0","method":"session/update","params":{"update":{"sessionUpdate":"\#(kind)","content":{"type":"text","text":"\#(text)"}}}}"#.utf8)
    }

    /// A session that has sent its question.
    private func asked(model: String = "", blocks: [ClaudeCLI.Block] = [.text("hej")]) throws -> ACPSession {
        var session = ACPSession(folder: "/tmp/x", model: model, blocks: blocks)
        _ = try session.receive(result(1, "{}"))
        _ = try session.receive(result(2, #"{"sessionId":"s"}"#))
        return session
    }

    @Test func theAnswerIsTheMessageAndNotTheThoughts() throws {
        var session = try asked()
        _ = try session.receive(update("agent_thought_chunk", text: "tänker"))
        _ = try session.receive(update("agent_message_chunk", text: "He"))
        _ = try session.receive(update("agent_message_chunk", text: "j!"))
        let last = try session.receive(result(4, #"{"stopReason":"end_turn"}"#))
        #expect(last.done && session.answer == "Hej!")
    }

    @Test func aCutOffAnswerIsNotShown() throws {
        var session = try asked()
        _ = try session.receive(update("agent_message_chunk", text: "He"))
        #expect(throws: AntigravityCLI.Failure.noAnswer) {
            try session.receive(result(4, #"{"stopReason":"max_tokens"}"#))
        }
        #expect(session.answer == nil)
    }

    @Test func aToolCallOrAnyRequestStopsTheSession() throws {
        for kind in ["tool_call", "tool_call_update", "something_new"] {
            var session = try asked()
            #expect(throws: AntigravityCLI.Failure.unsafeSession) { try session.receive(update(kind)) }
        }
        var session = try asked()
        let request = Data(#"{"jsonrpc":"2.0","id":9,"method":"session/request_permission","params":{}}"#.utf8)
        #expect(throws: AntigravityCLI.Failure.unsafeSession) { try session.receive(request) }
    }

    @Test func picturesAreSentAlong() throws {
        var session = ACPSession(folder: "/tmp/x", model: "", blocks: [.text("hej"), .jpeg(Data([1, 2, 3]))])
        _ = try session.receive(result(1, "{}"))
        let sent = try #require(try session.receive(result(2, #"{"sessionId":"s"}"#)).send.first)
        let prompt = try #require((try json(sent)["params"] as? [String: Any])?["prompt"] as? [[String: String]])
        #expect(prompt.last == ["type": "image", "mimeType": "image/jpeg", "data": "AQID"])
    }

    @Test func theModelIsSetBeforeTheQuestionAndNeverSwapped() throws {
        var session = ACPSession(folder: "/tmp/x", model: "gemini-a", blocks: [.text("hej")])
        _ = try session.receive(result(1, "{}"))
        let next = try #require(try session.receive(result(2, #"{"sessionId":"s"}"#)).send.first)
        #expect(try json(next)["method"] as? String == "session/set_config_option")
        // Told apart from no answer, so that only the default model is ever replaced.
        #expect(throws: AntigravityCLI.Failure.modelRefused) {
            try session.receive(Data(#"{"jsonrpc":"2.0","id":3,"error":{"code":-32602,"message":"Unknown model ID"}}"#.utf8))
        }
    }

    @Test func aMissingLoginIsNamed() throws {
        var session = ACPSession(folder: "/tmp/x", model: "", blocks: [])
        #expect(throws: AntigravityCLI.Failure.notLoggedIn) {
            try session.receive(Data(#"{"jsonrpc":"2.0","id":2,"error":{"code":-32000,"message":"Authentication required"}}"#.utf8))
        }
    }

    @Test func toolsAreDeniedAndNeverApprovedInAdvance() throws {
        let arguments = AntigravityCLI.arguments(folder: URL(filePath: "/tmp/x"))
        #expect(!arguments.contains("--dangerously-skip-permissions"))
        #expect(arguments.contains("/tmp/x/.gemini-data"))

        let files = AntigravityCLI.files(system: "Be brief.")
        let agent = try #require(files[".agents/agents/\(AntigravityCLI.agent)/agent.md"])
        #expect(agent.contains("name: \(AntigravityCLI.agent)") && agent.contains("excludeDefaultComponents: true"))
        let settings = try json(Data(try #require(files[".gemini-data/antigravity-cli/settings.json"]).utf8))
        #expect(settings["toolPermission"] as? String == "strict")
        #expect(try json(Data(try #require(files[".agents/hooks.json"]).utf8))["sno-no-tools"] != nil)
    }

    /// The hook fails open if its command breaks, so the command itself is run here.
    @Test func theHookAnswersDeny() async throws {
        let hooks = try #require(AntigravityCLI.files(system: "")[".agents/hooks.json"])
        let parsed = try #require(try JSONSerialization.jsonObject(with: Data(hooks.utf8)) as? [String: [String: [[String: Any]]]])
        let handlers = try #require(parsed["sno-no-tools"]?["PreToolUse"]?.first?["hooks"] as? [[String: String]])
        let command = try #require(handlers.first?["command"])
        let output = try await CLIProcess.run(URL(filePath: "/bin/sh"), ["-c", command], input: Data("{}".utf8))
        #expect(try json(output)["decision"] as? String == "deny")
    }

    @Test func modelsAndTheWeeklyLimitAreRead() {
        #expect(AntigravityCLI.models(from: "Fetching available models...\ngemini-a\tGemini A\n")
                == [AntigravityCLI.Model(id: "gemini-a", name: "Gemini A")])
        let report = #"{"command":{"data":{"groups":[{"buckets":[{"window":"weekly","remaining_fraction":0.96,"reset_time":"2027-01-02T19:54:56Z"}]}]}}}"#
        let limit = AntigravityCLI.weeklyLimit(from: Data(report.utf8))
        #expect(limit?.percent == 4 && limit?.resets != nil)
        #expect(AntigravityCLI.weeklyLimit(from: Data("nonsense".utf8)) == nil)
    }

    @MainActor @Test func anotherAIAsksForConsentAgain() {
        let state = AppState()
        state.calendarToClaude = true
        state.mailToClaude = true
        state.assistant = [AssistantTurn(question: "q", text: "a", fromAI: true)]
        state.aiProvider = .antigravity
        #expect(state.calendarToClaude == nil && state.mailToClaude == nil && state.assistant.isEmpty)
        #expect(state.defaults.string(forKey: AIProvider.key) == "antigravity")
    }
}
