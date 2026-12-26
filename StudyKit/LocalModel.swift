import Foundation
import FoundationModels

/// Apple's model on the Mac, for small chores only. It costs nothing and nothing leaves the computer.
///
/// It may suggest or add, never decide: nothing it says is counted, graded or shown as a fact. Every use
/// works without it, so a Mac with Apple Intelligence turned off only loses a little convenience.
struct LocalModel: Sendable {
    /// Other words for what a question is about, so that the right pages are found.
    var searchWords: @Sendable (_ question: String) async -> String
    /// Whether the first page of a file with an unclear name reads like lecture notes.
    var looksLikeNotes: @Sendable (_ firstPage: String) async -> Bool

    static let none = LocalModel(searchWords: { _ in "" }, looksLikeNotes: { _ in false })

    static let apple = LocalModel(
        searchWords: { question in
            guard SystemLanguageModel.default.availability == .available else { return "" }
            let session = LanguageModelSession(instructions: """
                You help search Swedish and English course material. Reply with up to eight single words that pages \
                about the question would contain: synonyms and the English terms. Only words, separated by spaces.
                """)
            let reply = try? await session.respond(to: question, options: GenerationOptions(temperature: 0))
            return String((reply?.content ?? "").prefix(200))
        },
        looksLikeNotes: { firstPage in
            guard SystemLanguageModel.default.availability == .available else { return false }
            // Several named kinds in plain text. A choice between only notes and other answered notes every time.
            let session = LanguageModelSession(instructions: """
                Du sorterar studentens kursfiler efter första sidan. Svara med exakt ett ord: ANTECKNINGAR, BOK, LABB, \
                FACIT, FORMELSAMLING, KURSPLAN eller ÖVRIGT.
                ANTECKNINGAR: någons egna korta anteckningar från en föreläsning, med förkortningar och påminnelser.
                """)
            let reply = try? await session.respond(to: "Sida:\n\(firstPage.prefix(1500))\nKategori:",
                                                   options: GenerationOptions(temperature: 0))
            return reply?.content.uppercased().hasPrefix("ANTECKNING") ?? false
        })
}
