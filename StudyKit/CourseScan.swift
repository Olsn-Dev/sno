import Foundation
import Vision

/// Reads course names and codes from a screenshot of a course list. Apple's text recognition on the Mac does
/// the reading, so the picture goes nowhere and is not saved.
enum CourseScan {
    struct Line {
        let text: String
        /// From the top left, as fractions of the picture.
        let x: Double
        let y: Double
    }

    struct Found: Identifiable, Equatable {
        var id: String { code }
        let name: String
        let code: String
    }

    static func lines(in image: Data) async throws -> [Line] {
        var request = RecognizeTextRequest()
        request.recognitionLanguages = [Locale.Language(identifier: "sv-SE"), Locale.Language(identifier: "en-US")]
        // Course codes are not words.
        request.usesLanguageCorrection = false
        return try await request.perform(on: image).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox.cgRect
            return Line(text: text, x: box.minX, y: 1 - box.maxY)
        }
    }

    /// Such as 1FA333 or SF1624. Terms like HT2026 look the same and are left out.
    private static let codePattern = "\\b(?!(?:HT|VT|ST)\\d{4}\\b)(?:\\d[A-Z]{2}\\d{3}|[A-Z]{2,3}\\d{3,4})\\b"

    static func courses(in lines: [Line]) -> [Found] {
        let sorted = lines.sorted { $0.y < $1.y }
        var found: [Found] = []
        for (index, line) in sorted.enumerated() {
            // The line under a title repeats the code between colons.
            guard !line.text.contains(":"),
                  let range = line.text.range(of: codePattern, options: .regularExpression) else { continue }
            let code = String(line.text[range])
            var name = String(line.text[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            // A long name wraps. The line above belongs to it when this one cannot be a name by itself.
            if name.count < 4 || name.first?.isLowercase == true,
               let above = sorted[..<index].last(where: { abs($0.x - line.x) < 0.02 && line.y - $0.y < 0.08 }),
               !above.text.contains(":"), above.text.range(of: codePattern, options: .regularExpression) == nil {
                name = "\(above.text) \(name)".trimmingCharacters(in: .whitespaces)
            }
            // A roman one, as in "design I", is often read as a bar or an l.
            name = name.replacingOccurrences(of: "(?<= )[|l](?=$| )", with: "I", options: .regularExpression)
                .replacingOccurrences(of: "|", with: "I")
            guard !name.isEmpty, !found.contains(where: { $0.code == code }) else { continue }
            found.append(Found(name: name, code: code))
        }
        return found
    }
}
