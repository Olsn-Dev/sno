import Foundation

extension AppState {
    /// The accounts that the fetched mail came from, by name.
    var mailAccounts: [String] {
        Set(mails.compactMap { $0.source?.account }).sorted()
    }

    func isSchool(account: String) -> Bool {
        mails.contains { $0.source?.account == account && $0.school }
    }

    func setSchool(_ school: Bool, account: String) {
        schoolAccounts[account] = school
        for index in mails.indices where mails[index].source?.account == account { mails[index].school = school }
        applySorting()
    }

    /// Lays the saved verdicts and the student's corrections on the listed mail.
    func applySorting() {
        for index in mails.indices {
            let mail = mails[index]
            guard let source = mail.source else { continue }
            // School and starred mail is never put away.
            let isProtected = mail.school || mail.starred
                || source.sender.lowercased().contains(/[@.]uu\.se\b/)
            let verdict = mailSorted[source.sortKey].map { isProtected ? $0.protected : $0.open }
            mails[index].isAd = verdict?.isAd == true && !notAdSenders.contains(source.sender)
            mails[index].need = handledMail.contains(source.sortKey) ? nil : verdict?.need
        }
    }

    /// Mail that has not been looked at yet, so the calm view cannot promise anything about it.
    var unsortedMail: Int {
        mails.count { mail in mail.source.map { mailSorted[$0.sortKey] == nil } ?? false }
    }

    /// Reads the text of new mail and lets Apple's model and the fixed rules sort it, all on this Mac.
    func sortMail() async {
        guard mailConnected, !mailSorting else { return }
        mailSorting = true
        defer { mailSorting = false }
        var tried: Set<String> = []
        while mailConnected {
            let pending = mails.compactMap(\.source).filter { mailSorted[$0.sortKey] == nil && !tried.contains($0.sortKey) }
            guard let account = pending.first?.account else { return }
            // A few at a time, so that the list fills in while the rest is read.
            let batch = Array(pending.filter { $0.account == account }.prefix(8))
            tried.formUnion(batch.map(\.sortKey))
            let texts = (try? await mailClient.texts(account: account, ids: batch.map(\.id), longest: 1500)) ?? [:]
            for message in batch {
                // Without its text a mail stays unsorted. It is never judged by the subject alone.
                guard let found = texts[message.id] else { continue }
                let kind = await mailModel.mailKind(message.senderName, message.subject, found.text)
                guard mailConnected else { return }
                func verdict(_ isProtected: Bool) -> MailVerdict {
                    MailVerdict.decide(kind: kind, sender: message.sender, subject: message.subject, text: found.text,
                                       isBulk: found.isBulk, isProtected: isProtected)
                }
                mailSorted[message.sortKey] = SortedMail(open: verdict(false), protected: verdict(true))
            }
            applySorting()
        }
    }

    func markNotAd(_ mail: MailThread) {
        guard let source = mail.source else { return }
        notAdSenders.insert(source.sender)
        applySorting()
    }

    func markHandled(_ mail: MailThread) {
        guard let source = mail.source else { return }
        handledMail.insert(source.sortKey)
        applySorting()
    }

    /// Only ever called from the student's own click, and macOS asks them first.
    func connectMail() async {
        mailConnected = true
        mails = []
        await refreshMail(asked: true)
        if mailProblem != nil && mails.isEmpty {
            let problem = mailProblem
            disconnectMail()
            mailProblem = problem
        }
    }

    func disconnectMail() {
        mailConnected = false
        mailProblem = nil
        mailRead = nil
        mailSummary = nil
        mailCalm = false
        mailSorted = [:]
        notAdSenders = []
        handledMail = []
        mailToClaude = nil
        mails = demoMails
    }

    /// Without a click, Mail is read at most once a minute. If it is not running it is started hidden.
    func refreshMail(asked: Bool = false, now: Date = .now) async {
        guard mailConnected, !mailLoading, !awaitingPermissions else { return }
        if !asked {
            guard mailRead.map({ now.timeIntervalSince($0) > 60 }) ?? true else { return }
        }
        mailLoading = true
        defer { mailLoading = false }
        let starting = !mailClient.isRunning()
        if starting { await mailClient.start() }
        do {
            let inbox: MailInbox
            do {
                inbox = try await mailClient.inbox()
            } catch let error as MailError where starting && error != .denied {
                // Mail that was just started may need a little longer.
                try await Task.sleep(for: .seconds(6))
                inbox = try await mailClient.inbox()
            }
            // Disconnected while waiting.
            guard mailConnected else { return }
            let known = Dictionary(mails.compactMap { mail in mail.source.map { ($0.key, mail) } },
                                   uniquingKeysWith: { first, _ in first })
            mails = inbox.messages.map { message in
                var mail = MailThread(sender: message.senderName, subject: message.subject,
                                      messages: known[message.key]?.messages ?? [], date: message.date,
                                      unread: message.unread, starred: message.flagged, school: schoolAccounts[message.account] ?? message.isUniversityAccount)
                mail.source = message
                if let old = known[message.key] { mail.id = old.id }
                return mail
            }
            mailSummary = inbox.isTroubled ? inbox.summary : nil
            applySorting()
            mailProblem = nil
            mailRead = now
        } catch {
            mailProblem = error.localizedDescription
        }
    }

    /// The text of one message, fetched when it is opened and kept only until Snø quits.
    func loadBody(of id: UUID) async {
        guard let mail = mails.first(where: { $0.id == id }), let source = mail.source, mail.messages.isEmpty else { return }
        if !mailClient.isRunning() { await mailClient.start() }
        let body = try? await mailClient.texts(account: source.account, ids: [source.id], longest: 20000)[source.id]?.text
        guard let index = mails.firstIndex(where: { $0.id == id }) else { return }
        mails[index].messages = [body ?? String(localized: "Texten gick inte att hämta. Öppna mejlet i Mail.")]
    }
}
