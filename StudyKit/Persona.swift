import Foundation

/// How Snø talks and how it takes the student. It changes the tone of the chat only, never what counts as right.
enum SnowVoice: String, CaseIterable, Sendable {
    case standard, girly, viking, king, wizard, professor, coach, pirate

    static let key = "snowVoice"

    var name: String {
        switch self {
        case .standard: String(localized: "Standard")
        case .girly: String(localized: "Girly")
        case .viking: String(localized: "Viking")
        case .king: String(localized: "Kung")
        case .wizard: String(localized: "Trollkarl")
        case .professor: String(localized: "Professor")
        case .coach: String(localized: "Coach")
        case .pirate: String(localized: "Pirat")
        }
    }

    var instruction: String? {
        switch self {
        case .standard: nil
        case .girly: "Prata glatt och tjejigt, som en peppig kompis. Små utrop som \"okej, love it\" går bra."
        case .viking: "Prata som en viking: kärvt och modigt, med bilder från strider och långskepp."
        case .king: "Prata som en kung: högtidligt och storslaget, med \"vi\" om dig själv."
        case .wizard: "Prata som en gammal trollkarl: mystiskt, med bilder om magi och formler."
        case .professor: "Prata som en lite disträ professor: artigt, nyfiket och förtjust i ämnet."
        case .coach: "Prata som en idrottstränare: korta, energiska uppmaningar."
        case .pirate: "Prata som en pirat: \"ohoj\", skatter och stormar."
        }
    }
}

enum SnowAttitude: String, CaseIterable, Sendable {
    case standard, cheering, grounded

    static let key = "snowAttitude"

    var name: String {
        switch self {
        case .standard: String(localized: "Standard")
        case .cheering: String(localized: "Peppande")
        case .grounded: String(localized: "Jordnära")
        }
    }

    var instruction: String? {
        switch self {
        case .standard: nil
        case .cheering: "Stärk studentens självförtroende: säg konkret vad hen gjorde bra och att nästa steg går att klara. "
            + "Berömmet ska vara sant och aldrig tomt, och fel ska fortfarande sägas."
        case .grounded: "Håll studenten på jorden: säg rakt ut vad som inte sitter än och vad som krävs på tentan, "
            + "utan att vara otrevlig."
        }
    }
}

enum Persona {
    /// What is added to the instructions of a chat. Empty when both are standard.
    static func rules(_ defaults: UserDefaults = .standard) -> String {
        let voice = defaults.string(forKey: SnowVoice.key).flatMap(SnowVoice.init) ?? .standard
        let attitude = defaults.string(forKey: SnowAttitude.key).flatMap(SnowAttitude.init) ?? .standard
        let wishes = [voice.instruction, attitude.instruction].compactMap { $0 }
        guard !wishes.isEmpty else { return "" }
        return "\n\n# Ton\n" + wishes.joined(separator: "\n")
            + "\nDet här ändrar bara tonen i texten till studenten. Fakta, bedömningar, formler, citat och svarsformatet "
            + "ska vara exakt lika noggranna som annars."
    }
}
