import Foundation

/// What Apple's model says a mail is about.
enum MailKind: String, Codable, Sendable, CaseIterable {
    case question = "SVARA", deadline = "DEADLINE", change = "ÄNDRING", cancelled = "INSTÄLLT"
    case security = "SÄKERHET", receipt = "KVITTO", ad = "REKLAM", newsletter = "NYHETSBREV", info = "INFO"
}

/// Why a mail is shown in the calm view. A fixed label, never text from the model.
enum MailNeed: String, Codable, Sendable {
    case answer, deadline, change, cancelled

    var title: String {
        switch self {
        case .answer: String(localized: "Någon vill ha svar")
        case .deadline: String(localized: "Deadline")
        case .change: String(localized: "Ändrad tid eller plats")
        case .cancelled: String(localized: "Inställt")
        }
    }
}

/// The verdicts for a mail that may be hidden and for one that may not, since that can change later.
struct SortedMail: Codable, Sendable, Equatable {
    var open: MailVerdict
    var protected: MailVerdict
}

/// The verdict on one mail. The model suggests and these fixed rules decide, since it is a small one.
struct MailVerdict: Codable, Sendable, Equatable {
    var isAd: Bool
    var need: MailNeed?

    /// `isBulk` is a mail with a way to unsubscribe. `isProtected` is school or flagged mail, never an ad.
    static func decide(kind: MailKind?, sender: String, subject: String, text: String,
                       isBulk: Bool, isProtected: Bool) -> MailVerdict {
        // Two signs are needed before a mail is put away as an ad.
        let isAd = isBulk && !isProtected && (kind == .ad || kind == .newsletter)
        if isAd || isBulk && !isProtected { return MailVerdict(isAd: isAd, need: nil) }
        if kind == .security || kind == .receipt || kind == .ad || kind == .newsletter {
            return MailVerdict(isAd: false, need: nil)
        }
        let all = "\(subject)\n\(text.prefix(1500))".lowercased()
        func mentions(_ words: [String]) -> Bool { words.contains { all.contains($0) } }
        let need: MailNeed? = switch kind {
        case .deadline: .deadline
        case .change: .change
        case .cancelled: .cancelled
        case .question: .answer
        // The words that must not slip through, whatever the model thought.
        default:
            if mentions(["inställd", "inställt", "utgår", "cancelled", "canceled"]) {
                .cancelled
            } else if mentions(["deadline", "sista dag", "sista datum", "förläng", "senast ", "due date", "due "]) {
                .deadline
            } else if mentions(["flyttad", "flyttas", "flyttats", "ny sal", "ny tid", "i stället för", "istället för",
                                "rescheduled", "postponed", "moved to", "new room", "new time", "instead of"]) {
                .change
            } else if !isAutomated(sender) && mentions(["?", "kan du", "kan ni", "svara", "återkom", "anmäl",
                                                        "du måste", "du behöver skicka", "please reply", "let me know",
                                                        "can you", "could you", "please respond", "sign up"])
                        && !mentions(["behöver inte göra något", "går inte att svara"]) {
                .answer
            } else {
                nil
            }
        }
        return MailVerdict(isAd: false, need: need)
    }

    static func isAutomated(_ sender: String) -> Bool {
        let sender = sender.lowercased()
        return ["noreply", "no-reply", "no_reply", "donotreply", "do-not-reply", "notifications@", "mailer-daemon"]
            .contains { sender.contains($0) }
    }
}
