import AppKit

/// Reads the inboxes of Apple's Mail app. The script only reads properties: it never deletes, moves, marks or
/// sends anything. macOS has no read-only permission for this, so that promise is kept here.
struct MailMessage: Decodable, Sendable, Equatable {
    let account: String
    let address: String
    let id: Int
    let messageId: String
    let subject: String
    let sender: String
    let date: Date
    let unread: Bool
    let flagged: Bool

    var key: String { "\(account)|\(id)" }
    /// Stays the same when the mail is read again.
    var sortKey: String { messageId.isEmpty ? key : messageId }

    /// `Anna Berg <anna@uu.se>` is shown as `Anna Berg`.
    var senderName: String {
        guard let bracket = sender.firstIndex(of: "<") else { return sender }
        let name = sender[..<bracket].trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        return name.isEmpty ? sender.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) : name
    }

    /// What an account counts as until the student says otherwise: a university address is school.
    var isUniversityAccount: Bool {
        address.lowercased().contains(/[@.]uu\.se\b/)
    }
}

enum MailError: LocalizedError, Equatable {
    case denied, failed
    /// Mail did not answer in time.
    case silent
    /// Another error from Mail, by its number. Never its text, which could quote a mail.
    case number(Int)

    static func from(_ complaint: String, timedOut: Bool) -> MailError {
        if complaint.contains("-1743") { return .denied }
        if timedOut || complaint.contains("-1712") { return .silent }
        guard let match = complaint.firstMatch(of: /\((-?\d+)\)/), let number = Int(match.1) else { return .failed }
        return .number(number)
    }

    var errorDescription: String? {
        switch self {
        case .denied: String(localized: "macOS ger inte Snø åtkomst till Mail. Ändra det under Integritet och säkerhet, Automation.")
        case .failed: String(localized: "Det gick inte att läsa från Mail. Avsluta Mail med ⌘Q, öppna det igen och försök på nytt.")
        case .silent: String(localized: "Mail svarar inte. Avsluta Mail med ⌘Q, öppna det igen och försök på nytt.")
        case .number(let number): String(localized: "Det gick inte att läsa från Mail (fel \(String(number))). Starta om Mail om det fortsätter.")
        }
    }
}

struct MailText: Sendable, Equatable {
    var text: String
    /// It carries a way to unsubscribe, as mail sent to many does.
    var isBulk: Bool
}

struct MailInbox: Sendable, Equatable {
    var messages: [MailMessage] = []
    /// How many accounts Mail says are switched on.
    var accounts = 0
    var problems: [String] = []
    /// Records that did not look as expected.
    var unreadable = 0

    /// Whether the student should be shown the summary below.
    var isTroubled: Bool { messages.isEmpty || !problems.isEmpty || unreadable > 0 }

    /// Only counts and error numbers, so that it can be shown and shared without giving any mail away.
    var summary: String {
        var parts = [String(localized: "Konton i Mail: \(accounts)"), String(localized: "Hämtade mejl: \(messages.count)")]
        if !problems.isEmpty { parts.append(String(localized: "Fel: \(problems.joined(separator: ", "))")) }
        if unreadable > 0 { parts.append(String(localized: "Oläsliga: \(unreadable)")) }
        return parts.joined(separator: " · ")
    }
}

struct MailClient: Sendable {
    var isRunning: @Sendable () -> Bool
    /// Runs the script below with these arguments and returns what it prints.
    var run: @Sendable ([String]) async throws -> String
    /// Starts Mail hidden, so that it stays out of the way.
    var start: @Sendable () async -> Void = {}

    /// Used by tests, so that they never touch the student's mail.
    static let none = MailClient(isRunning: { false }, run: { _ in throw MailError.failed })

    static let perAccount = 40

    func inbox(now: Date = .now) async throws -> MailInbox {
        let output = try await run(["list", String(Self.perAccount)])
        return Self.parse(output, now: now)
    }

    /// One record a message, its fields apart by the unit separator. The date comes as seconds ago, which no
    /// language or time zone setting can change. A record starting with "#" counts the accounts, and one with
    /// "!" is the number of an error, never a text that could quote a mail.
    static func parse(_ output: String, now: Date) -> MailInbox {
        var inbox = MailInbox()
        for record in output.split(separator: "\u{1E}") {
            let fields = record.trimmingCharacters(in: .newlines).split(separator: "\u{1F}", omittingEmptySubsequences: false)
                .map(String.init)
            if fields.count == 2, fields[0] == "#" {
                inbox.accounts = Int(fields[1]) ?? 0
            } else if fields.count == 2, fields[0] == "!" {
                inbox.problems.append(fields[1].filter { "-/0123456789".contains($0) })
            } else if fields.count == 9, let id = Int(fields[2]),
                      let age = TimeInterval(fields[6].replacing(",", with: ".")) {
                inbox.messages.append(MailMessage(account: fields[0], address: fields[1], id: id, messageId: fields[3],
                                                  subject: fields[4], sender: fields[5], date: now.addingTimeInterval(-age),
                                                  unread: fields[7] == "false", flagged: fields[8] == "true"))
            } else if !fields.allSatisfy(\.isEmpty) {
                inbox.unreadable += 1
            }
        }
        inbox.messages.sort { $0.date > $1.date }
        return inbox
    }

    /// The texts of some messages of one account. One that could not be read is left out.
    func texts(account: String, ids: [Int], longest: Int) async throws -> [Int: MailText] {
        let output = try await run(["texts", account, ids.map(String.init).joined(separator: ","), String(longest)])
        var texts: [Int: MailText] = [:]
        for record in output.split(separator: "\u{1E}") {
            let fields = record.split(separator: "\u{1F}", maxSplits: 2, omittingEmptySubsequences: false)
            guard fields.count == 3, let id = Int(fields[0].trimmingCharacters(in: .whitespacesAndNewlines)) else { continue }
            texts[id] = MailText(text: fields[2].trimmingCharacters(in: .whitespacesAndNewlines), isBulk: fields[1] == "true")
        }
        return texts
    }

    /// Opens the message in Mail, where the student can answer it.
    static func link(messageID: String) -> URL? {
        messageID.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            .flatMap { URL(string: "message://%3C\($0)%3E") }
    }

    /// Arguments reach the script as data. Nothing from a mail is ever made part of the code.
    /// Only the newest messages are asked for, however large the inbox is.
    static let script = """
    -- Returns the account's inbox and the last error number met while looking for it.
    on inboxOf(theAccount)
        set lastError to 0
        tell application "Mail"
            repeat with boxName in {"INBOX", "Inbox", "Inkorg"}
                set wantedName to contents of boxName
                try
                    set theBox to mailbox wantedName of theAccount
                    get name of theBox
                    return {theBox, 0}
                on error number problem
                    set lastError to problem
                end try
            end repeat
            try
                repeat with candidate in (get mailboxes of theAccount)
                    if name of candidate is in {"INBOX", "Inkorg"} then return {contents of candidate, 0}
                end repeat
            on error number problem
                set lastError to problem
            end try
            -- Mail's own combined inbox has one part per account, whatever they are called.
            try
                set accountId to id of theAccount
                repeat with candidate in (get mailboxes of inbox)
                    if id of account of candidate is accountId then return {contents of candidate, 0}
                end repeat
            on error number problem
                set lastError to problem
            end try
        end tell
        return {missing value, lastError}
    end inboxOf

    on recordOf(values, fieldEnd)
        set AppleScript's text item delimiters to fieldEnd
        return values as text
    end recordOf

    on run argv
        -- The text of named messages: "texts", account, ids with commas between, longest text.
        if item 1 of argv is "texts" then
            set fieldEnd to character id 31
            set AppleScript's text item delimiters to ","
            set wantedIds to text items of (item 3 of argv)
            set longest to (item 4 of argv) as integer
            set found to {}
            tell application "Mail" to set theAccount to account (item 2 of argv)
            set theBox to item 1 of my inboxOf(theAccount)
            tell application "Mail"
                set total to count of messages of theBox
                set oldestFirst to false
                try
                    set oldestFirst to (date received of message 1 of theBox) < (date received of message -1 of theBox)
                end try
                set amount to total
                if amount > 100 then set amount to 100
                set remaining to count of wantedIds
                repeat with k from 1 to amount
                    if remaining is 0 then exit repeat
                    set slot to k
                    if oldestFirst then set slot to total - k + 1
                    try
                        set theMessage to message slot of theBox
                        set theId to (id of theMessage) as text
                        if wantedIds contains theId then
                            set remaining to remaining - 1
                            set theText to (content of theMessage) as text
                            if (count of theText) > longest then set theText to text 1 thru longest of theText
                            set bulk to false
                            try
                                set bulk to (all headers of theMessage) contains "List-Unsubscribe"
                            end try
                            set end of found to my recordOf({theId, bulk, theText}, fieldEnd)
                        end if
                    end try
                end repeat
            end tell
            set AppleScript's text item delimiters to character id 30
            return found as text
        end if
        set wanted to (item 2 of argv) as integer
        set fieldEnd to character id 31
        set recordEnd to character id 30
        set found to {}
        tell application "Mail"
            set active to 0
        repeat with accountRef in (get accounts)
            set theAccount to contents of accountRef
            if enabled of theAccount then
                set active to active + 1
                set {theBox, lookupError} to my inboxOf(theAccount)
                if theBox is missing value then
                    set folderCount to -1
                    try
                        set folderCount to count of mailboxes of theAccount
                    end try
                    set end of found to "!" & fieldEnd & lookupError & "/" & folderCount
                else
                    set accountName to ""
                    set ownEmail to ""
                    try
                        set accountName to (name of theAccount) as text
                    end try
                    try
                        set ownEmail to (item 1 of (get email addresses of theAccount)) as text
                    end try
                    set oldestFirst to false
                    try
                        set oldestFirst to (date received of message 1 of theBox) < (date received of message -1 of theBox)
                    end try
                    -- One message at a time. Asking for a property of many messages at once fails with some accounts.
                    set stage to 1
                    try
                        set total to count of messages of theBox
                        set stage to 2
                        set amount to total
                        if amount > wanted then set amount to wanted
                        repeat with k from 1 to amount
                            set slot to k
                            if oldestFirst then set slot to total - k + 1
                            set theMessage to message slot of theBox
                            set age to ((current date) - (date received of theMessage)) as integer
                            set end of found to my recordOf({accountName, ownEmail, id of theMessage, ¬
                                message id of theMessage, subject of theMessage, sender of theMessage, age, ¬
                                read status of theMessage, flagged status of theMessage}, fieldEnd)
                        end repeat
                    on error number problem
                        set end of found to "!" & fieldEnd & problem & "/" & stage
                    end try
                end if
            end if
        end repeat
    end tell
    set end of found to "#" & fieldEnd & active
        set AppleScript's text item delimiters to recordEnd
        return found as text
    end run
    """

    static func live() -> MailClient {
        MailClient(isRunning: {
            !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").isEmpty
        }, run: { arguments in
            try await Task.detached {
                let process = Process()
                process.executableURL = URL(filePath: "/usr/bin/osascript")
                process.arguments = ["-e", script] + arguments
                let output = Pipe(), errors = Pipe()
                process.standardOutput = output
                process.standardError = errors
                try process.run()
                let timeout = DispatchWorkItem { process.terminate() }
                DispatchQueue.global().asyncAfter(deadline: .now() + 90, execute: timeout)
                // Read before waiting, so that a long answer cannot fill the pipe and stall.
                let data = output.fileHandleForReading.readDataToEndOfFile()
                let complaint = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                process.waitUntilExit()
                timeout.cancel()
                guard process.terminationStatus == 0 else {
                    throw MailError.from(complaint, timedOut: process.terminationReason == .uncaughtSignal)
                }
                return String(decoding: data, as: UTF8.self)
            }.value
        }, start: {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") else { return }
            let quietly = NSWorkspace.OpenConfiguration()
            quietly.activates = false
            quietly.hides = true
            quietly.addsToRecentItems = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: quietly)
            // A moment to get ready before it is asked anything.
            try? await Task.sleep(for: .seconds(4))
        })
    }
}
