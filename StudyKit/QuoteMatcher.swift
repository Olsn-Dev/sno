import Foundation

/// Checks in code that a quote really is on a page. Text read from a PDF often loses or gains spaces and
/// line breaks, so those, hyphenation at a line end and letter case are ignored. Every other character has to
/// match, minus signs included.
enum QuoteMatcher {
    static let minimumLength = 6

    /// Where the quote is in `text`, or nil when it is not there.
    static func range(of quote: String, in text: String) -> NSRange? {
        let needle = fold(quote).characters
        guard needle.count >= minimumLength else { return nil }
        let haystack = fold(text)
        guard haystack.characters.count >= needle.count else { return nil }
        for start in 0...(haystack.characters.count - needle.count)
        where haystack.characters[start..<start + needle.count].elementsEqual(needle) {
            let lower = haystack.origins[start].lowerBound
            let upper = haystack.origins[start + needle.count - 1].upperBound
            return NSRange(lower..<upper, in: text)
        }
        return nil
    }

    /// The comparable characters, each with the place in the original it came from.
    static func fold(_ text: String) -> (characters: [Character], origins: [Range<String.Index>]) {
        var characters: [Character] = []
        var origins: [Range<String.Index>] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            for character in String(text[index]).precomposedStringWithCompatibilityMapping.lowercased() {
                if character.isWhitespace || character == "\u{00AD}" { continue }
                let dash = "-‐‑–—−".contains(character)
                // A hyphen that splits a word over two lines is not part of the text.
                if dash, next < text.endIndex, text[next].isNewline { continue }
                let plain: Character = if dash {
                    "-"
                } else if "”“„".contains(character) {
                    "\""
                } else if "’‘".contains(character) {
                    "'"
                } else {
                    character
                }
                characters.append(plain)
                origins.append(index..<next)
            }
            index = next
        }
        return (characters, origins)
    }
}
