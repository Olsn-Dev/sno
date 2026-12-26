import Foundation
import Testing
@testable import Sno

/// A made up Mail. The real one is never touched.
private final class FakeMail: @unchecked Sendable {
    var calls: [[String]] = []
    var running = true
    var starts = 0
    var error: MailError?
    var client: MailClient {
        MailClient(isRunning: { [self] in running }, run: { [self] arguments in
            calls.append(arguments)
            if let error { throw error }
            if arguments[0] == "texts" {
                if arguments[1] == "Skola" { return "1\u{1F}false\u{1F}Hej!\n" }
                return "1\u{1F}true\u{1F}Stor rea\n"
            }
            return [["Skola", "a@student.uu.se", "1", "x@y", "HEMLIGT ÄMNE", "Anna Berg <anna@gmail.example>", "90000", "false", "false"],
                    ["Privat", "b@example.com", "1", "z@y", "Nyare", "<c@example.com>", "60", "true", "true"]]
                .map { $0.joined(separator: "\u{1F}") }.joined(separator: "\u{1E}") + "\n"
        }, start: { [self] in starts += 1 })
    }
}

@MainActor @Suite struct MailTests {
    private let fake = FakeMail()

    private func connected() async -> AppState {
        let state = AppState(store: .inMemory(), defaults: UserDefaults(suiteName: "SnoTests.mail.\(UUID().uuidString)")!, mail: fake.client)
        await state.connectMail()
        return state
    }

    @Test func theInboxReplacesTheDemoMail() async {
        let state = await connected()
        #expect(state.mails.map(\.subject) == ["Nyare", "HEMLIGT ÄMNE"])
        #expect(state.mails.map(\.sender) == ["c@example.com", "Anna Berg"])
        #expect(state.mails.map(\.school) == [false, true] && state.unreadCount == 1)
        let id = state.mails[1].id
        await state.loadBody(of: id)
        await state.refreshMail(asked: true)
        #expect(state.mails[1].id == id && state.mails[1].messages == ["Hej!"])
        state.reset()
        #expect(state.mails.count == 2)
        state.disconnectMail()
        #expect(state.mails.count > 2)
    }

    @Test func theStudentChoosesWhatAnAccountCountsAs() async {
        let state = await connected()
        #expect(state.mailAccounts == ["Privat", "Skola"])
        state.setSchool(true, account: "Privat")
        state.setSchool(false, account: "Skola")
        await state.refreshMail(asked: true)
        #expect(state.mails.filter { MailFilter.school.matches($0) }.map(\.subject) == ["Nyare"])
        #expect(state.mails.filter { MailFilter.personal.matches($0) }.map(\.subject) == ["HEMLIGT ÄMNE"])
    }

    @Test func advertisingIsPutAwayAndSchoolMailNeverIs() async {
        var model = LocalModel.none
        model.mailKind = { _, _, _ in .ad }
        let state = AppState(store: .inMemory(), mail: fake.client, mailModel: model)
        await state.connectMail()
        #expect(state.unsortedMail == 2)
        state.setSchool(false, account: "Privat")
        await state.sortMail()
        #expect(state.unsortedMail == 0)
        // The flagged one stays, however much it looks like an ad.
        #expect(state.mails.allSatisfy { !$0.isAd })
        state.mails[0].starred = false
        state.applySorting()
        #expect(state.mails.map(\.isAd) == [true, false])
        state.markNotAd(state.mails[0])
        #expect(state.mails.allSatisfy { !$0.isAd })
    }

    @Test func theRulesAroundTheModel() {
        func decide(_ kind: MailKind?, _ text: String, sender: String = "Anna <a@example.com>",
                    bulk: Bool = false, protected: Bool = false) -> MailVerdict {
            MailVerdict.decide(kind: kind, sender: sender, subject: "Ämne", text: text, isBulk: bulk, isProtected: protected)
        }
        #expect(decide(.ad, "Rea", bulk: true).isAd)
        #expect(!decide(.ad, "Rea", bulk: true, protected: true).isAd)
        #expect(!decide(.info, "Nytt", bulk: true).isAd && !decide(nil, "Rea", bulk: true).isAd)
        #expect(decide(.info, "Kan du skicka filen?").need == .answer)
        #expect(decide(nil, "Föreläsningen är inställd", protected: true).need == .cancelled)
        #expect(decide(.info, "Ny deadline fredag").need == .deadline)
        #expect(decide(.security, "Kontrollera ditt konto senast fredag").need == nil)
        #expect(decide(.info, "Har du sett?", sender: "noreply@example.com").need == nil)
        var mail = MailThread(sender: "a", subject: "b", messages: [], date: .now, unread: true)
        mail.need = .answer
        #expect(MailFilter.isCalm(mail) && !MailFilter.isCalm(mail, now: .now.addingTimeInterval(30 * 86400)))
        mail.isAd = true
        #expect(!MailFilter.inbox.matches(mail) && MailFilter.ads.matches(mail) && !MailFilter.isCalm(mail))
    }

    @Test func mailIsStartedHiddenOnlyWhenItIsNotRunning() async {
        let state = await connected()
        #expect(fake.starts == 0)
        let count = fake.calls.count
        await state.refreshMail()
        #expect(fake.calls.count == count)
        fake.running = false
        await state.refreshMail(now: .now.addingTimeInterval(120))
        #expect(fake.starts == 1 && fake.calls.count == count + 1)
    }

    @Test func aRefusalLeavesMailUnconnected() async {
        fake.error = .denied
        let state = await connected()
        #expect(!state.mailConnected && state.mailProblem == MailError.denied.errorDescription)
    }

    @Test func theSummaryCountsWithoutQuotingAnyMail() async throws {
        let client = MailClient(isRunning: { true }, run: { _ in "!\u{1F}-10006\u{1E}konstig\u{1E}#\u{1F}2\n" })
        let inbox = try await client.inbox()
        #expect(inbox.accounts == 2 && inbox.problems == ["-10006"] && inbox.unreadable == 1 && inbox.messages.isEmpty)
        #expect(!inbox.summary.contains("konstig"))
    }

    @Test func subjectsAreOnlySentToClaudeAfterAYes() async {
        let state = await connected()
        final class Sent: @unchecked Sendable { var prompts: [String] = [] }
        let sent = Sent()
        for consent in [nil, false, true] as [Bool?] {
            state.mailToClaude = consent
            await state.ask("Har jag några mejl?", study: nil, model: .sonnet) { blocks, _, _ in
                if case .text(let prompt) = blocks[0] { sent.prompts.append(prompt) }
                return "Svar"
            }
        }
        #expect(sent.prompts.map { $0.contains("HEMLIGT") } == [false, false, true])
        #expect(sent.prompts.allSatisfy { !$0.contains("Hej!") })
    }

    @Test func theScriptOnlyReads() {
        let scripts = MailClient.script
        for word in ["send ", "delete", "move ", "make ", "duplicate", "forward", "reply", "set read status",
                     "set flagged status", "do shell script", ".send(", ".move(", "readStatus =", "doShellScript"] {
            #expect(!scripts.contains(word), "\(word)")
        }
        #expect(MailClient.link(messageID: "a b@c")?.absoluteString == "message://%3Ca%20b%40c%3E")
    }
}
