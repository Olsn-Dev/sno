import Foundation
import Testing
@testable import Sno

@Suite struct ClaudeCLITests {
    @Test func noKeyOrEndpointFromTheParentReachesClaude() {
        let environment = ClaudeCLI.environment(from: [
            "HOME": "/tmp/home", "ANTHROPIC_API_KEY": "x", "ANTHROPIC_AUTH_TOKEN": "x",
            "ANTHROPIC_BASE_URL": "x", "CLAUDE_CODE_USE_BEDROCK": "1",
        ])
        #expect(environment.keys.sorted() == ["HOME", "PATH"])
    }

    @Test func claudeGetsNoToolsAndIsNeverRunBare() {
        let arguments = ClaudeCLI.arguments(prompt: "hi", model: .sonnet)
        #expect(!arguments.contains("--bare"))
        #expect(arguments.contains("claude-sonnet-5-6"))
        #expect(arguments.contains("--strict-mcp-config"))
        let tools = arguments.firstIndex(of: "--tools")
        #expect(tools.map { arguments[$0 + 1] } == "")
    }

    @Test func onlyASubscriptionLoginIsAccepted() throws {
        try ClaudeCLI.checkAuth(Data(#"{"loggedIn":true,"authMethod":"claude.ai"}"#.utf8))
        #expect(throws: ClaudeCLI.Failure.notLoggedIn) {
            try ClaudeCLI.checkAuth(Data(#"{"loggedIn":false,"authMethod":"none"}"#.utf8))
        }
        #expect(throws: ClaudeCLI.Failure.notSubscription("api_key")) {
            try ClaudeCLI.checkAuth(Data(#"{"loggedIn":true,"authMethod":"api_key"}"#.utf8))
        }
    }

    @Test func readsTheAnswerFromAVerifiedSession() throws {
        let stream = """
        {"type":"system","subtype":"init","apiKeySource":"none","tools":[],"mcp_servers":[]}
        {"type":"result","is_error":false,"result":"Hej!"}
        """
        #expect(try ClaudeCLI.answer(fromStream: stream) == "Hej!")
    }

    @Test(arguments: [
        #"{"type":"system","subtype":"init","apiKeySource":"ANTHROPIC_API_KEY","tools":[]}"#,
        #"{"type":"system","subtype":"init","apiKeySource":"none","tools":["Bash"]}"#,
        #"{"type":"result","result":"unverified"}"#,
    ])
    func refusesASessionThatIsNotSetUpAsExpected(line: String) {
        #expect(throws: ClaudeCLI.Failure.self) { try ClaudeCLI.answer(fromStream: line) }
    }

    @Test func readsBothLimitsAndTheirResetTimes() throws {
        let report = """
        Current session: 20% used · 4h 8m of 5h · resets Dec 26 at 2:10pm (Europe/Stockholm)
        Current week (all models): 5% used · day 6 of 7 · resets Jan 2 at 12am (Europe/Stockholm)
        Top subagents: web-fetch 1%
        """
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-26T10:00:00Z"))
        let usage = ClaudeUsage.parse(report, now: now)
        #expect(usage.session == .init(percent: 20, resets: ISO8601DateFormatter().date(from: "2026-12-26T13:10:00Z")))
        // A January reset seen in December belongs to the next year.
        #expect(usage.week == .init(percent: 5, resets: ISO8601DateFormatter().date(from: "2027-01-01T23:00:00Z")))
    }

    @Test func anUnknownReportGivesNoLimits() {
        #expect(ClaudeUsage.parse("Something else") == ClaudeUsage(session: nil, week: nil))
    }

    @Test func theLightestTasksAlwaysUseHaiku() {
        for preferred in ClaudeModel.allCases {
            #expect(ClaudeModel.forTask(.connectionTest, preferred: preferred) == .haiku)
        }
    }

    @Test func opusIsOnlyUsedWhenChosen() {
        #expect(ClaudeModel.forTask(.grading, preferred: .sonnet) == .sonnet)
        #expect(ClaudeModel.forTask(.grading, preferred: .haiku) == .sonnet)
        #expect(ClaudeModel.forTask(.chat, preferred: .opus) == .opus)
        // A wrong flashcard gets memorised, so they are not left to the smallest model.
        #expect(ClaudeModel.forTask(.flashcards, preferred: .sonnet) == .sonnet)
    }
}
