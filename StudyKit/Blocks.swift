import Foundation

/// The reply format for everything that may contain formulas. JSON would misread their backslashes.
///
///     === name
///     key: value
///     Free text until the next line that starts with ===.
struct ReplyBlock: Equatable, Sendable {
    let name: String
    let fields: [String: String]
    let body: String

    static let instructions = """
    Reply only with blocks. A block starts with a line "=== name", then its "key: value" lines, then its free text.
    Put every formula on its own line between $$ and $$ in simple LaTeX (\\frac, \\sqrt, \\dot, \\cdot, ^, _, Greek
    letters, no environments). Elsewhere use plain symbols. No Markdown. Write in Swedish.
    """

    static func parse(_ reply: String, keys: Set<String>) -> [ReplyBlock] {
        var blocks: [(name: String, fields: [String: String], lines: [String])] = []
        for line in reply.components(separatedBy: .newlines) {
            if line.hasPrefix("===") {
                let name = line.drop { $0 == "=" }.trimmingCharacters(in: .whitespaces).lowercased()
                blocks.append((name, [:], []))
                continue
            }
            guard !blocks.isEmpty else { continue }
            let last = blocks.count - 1
            if blocks[last].lines.isEmpty, line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if blocks[last].lines.isEmpty, let colon = line.firstIndex(of: ":") {
                let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                if keys.contains(key) {
                    blocks[last].fields[key] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    continue
                }
            }
            blocks[last].lines.append(line)
        }
        return blocks.map {
            ReplyBlock(name: $0.name, fields: $0.fields,
                       body: $0.lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// The number a value starts with, written the Swedish or the English way, so "2 p" and "1,5 av 2" work.
    func number(_ key: String) -> Double? {
        fields[key].flatMap {
            Double($0.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-")
                .prefix { $0.isASCII && ($0.isNumber || $0 == "." || $0 == "-") })
        }
    }

    /// A one word value such as "fel.", without its punctuation.
    func word(_ key: String) -> String? {
        fields[key]?.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)).lowercased()
    }
}
