import Foundation

/// Finding the way in a course book. The table of contents is what gets sent, since it lists the printed page numbers
/// of every part and lets Claude match a Swedish topic to a heading in another language.
enum BookPages {
    static let contentsLimit = 24_000

    /// "Which pages", "what chapter" and the like, unless it is about the notes or an exam.
    static func asksWhere(_ question: String) -> Bool {
        let words = words(of: question)
        if !namesBook(question),
           words.contains(where: { $0.hasPrefix("anteckning") || $0.hasPrefix("tenta") || ["notes", "exam", "exams"].contains($0) }) {
            return false
        }
        let text = words.joined(separator: " ")
        let phrases = ["vilka sidor", "vilken sida", "vilket kapitel", "vilka kapitel", "which page", "which pages",
                       "what page", "which chapter", "what chapter"]
        if phrases.contains(where: text.contains) { return true }
        let places: Set = ["sida", "sidor", "sidan", "kapitel", "kapitlet", "var", "page", "pages", "chapter", "where"]
        return namesBook(question) && words.contains(where: places.contains)
    }

    static func namesBook(_ question: String) -> Bool {
        words(of: question).contains { ["bok", "boken", "kursbok", "kursboken", "läroboken", "book", "textbook"].contains($0) }
    }

    private static func words(of text: String) -> [String] {
        text.lowercased().split { !$0.isLetter }.map(String.init)
    }

    /// The pages near the start of a book where most lines end in a page number.
    static func contents(of pages: [MaterialPage]) -> [MaterialPage] {
        var used = 0
        return pages.filter { page in
            guard page.number <= 40, looksLikeContents(page.text), used + page.text.count <= contentsLimit else { return false }
            used += page.text.count
            return true
        }
    }

    static func looksLikeContents(_ text: String) -> Bool {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let numbered = lines.count { $0.wholeMatch(of: /.*\p{L}.*?(\s|\.)\d{1,4}/) != nil }
        return numbered >= 5 && numbered * 5 >= lines.count * 2
    }

    static let noContentsNote = """
    No table of contents was found in the course book. The page attributes above are positions in the PDF file, not the
    printed page numbers. Say so, and call them PDF pages.
    """

    static let note = """
    The pages above are the table of contents of the course book. For each topic asked about, answer with the chapter,
    section and printed page numbers as listed there. Topic names may be in another language than the book. Never give
    a page number that is not written there.
    """
}
