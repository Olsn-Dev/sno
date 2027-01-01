import Foundation

/// A figure the AI describes and Snø draws. It is only data: nothing in it is run or fetched.
struct Figure: Equatable, Sendable, Decodable {
    enum Kind: String, Decodable, Sendable { case beam, graph, flow, sketch }

    struct Support: Equatable, Sendable, Decodable {
        enum Kind: String, Decodable, Sendable { case pin, roller, fixed }
        let at: Double
        let type: Kind
        let label: String?
    }

    struct Load: Equatable, Sendable, Decodable {
        enum Kind: String, Decodable, Sendable { case force, spread, moment }
        let type: Kind
        let at: Double
        /// Where a spread load ends.
        let to: Double?
        let label: String?
        /// Forces point down and moments turn clockwise unless told otherwise.
        let up: Bool?
        let counterclockwise: Bool?
    }

    struct Curve: Equatable, Sendable, Decodable {
        let label: String?
        let points: [[Double]]
        let dashed: Bool?
    }

    struct Mark: Equatable, Sendable, Decodable {
        let at: [Double]
        let label: String
    }

    struct Box: Equatable, Sendable, Decodable {
        let id: String
        let text: String
        let col: Int
        let row: Int
    }

    struct Link: Equatable, Sendable, Decodable {
        let from: String
        let to: String
        let label: String?
    }

    struct Shape: Equatable, Sendable, Decodable {
        enum Kind: String, Decodable, Sendable { case line, arrow, rect, circle, polygon, curve, text, dimension }
        enum Tone: String, Decodable, Sendable { case ink, muted, accent, load }
        let type: Kind
        let points: [[Double]]
        /// The radius of a circle.
        let r: Double?
        let label: String?
        let color: Tone?
        let dashed: Bool?
    }

    let kind: Kind
    /// Read aloud, and what the AI is told about the figure later on.
    let title: String
    var length: Double?
    var unit: String?
    var supports: [Support]?
    var loads: [Load]?
    var x: String?
    var y: String?
    var curves: [Curve]?
    var marks: [Mark]?
    /// False for a graph that only shows a shape.
    var ticks: Bool?
    var boxes: [Box]?
    var links: [Link]?
    var shapes: [Shape]?
    var height: Double?
}

extension Figure {
    /// Nil for anything that cannot be drawn as it is meant.
    static func read(_ json: String) -> Figure? {
        guard json.utf8.count <= 20_000, let figure = try? JSONDecoder().decode(Figure.self, from: Data(json.utf8)),
              figure.isDrawable else { return nil }
        return figure
    }

    private var isDrawable: Bool {
        func fine(_ point: [Double], within limit: Double = 1e9) -> Bool {
            point.count == 2 && point.allSatisfy { $0.isFinite && abs($0) <= limit }
        }
        switch kind {
        case .beam:
            guard let length, length.isFinite, length > 0, length <= 1e9 else { return false }
            let supports = supports ?? [], loads = loads ?? []
            let places = supports.map(\.at) + loads.map(\.at) + loads.compactMap(\.to)
            return !supports.isEmpty && supports.count <= 6 && loads.count <= 8
                && places.allSatisfy { $0 >= 0 && $0 <= length }
                && loads.allSatisfy { $0.type != .spread || ($0.to ?? 0) > $0.at }
        case .graph:
            let curves = curves ?? [], marks = marks ?? []
            return !curves.isEmpty && curves.count <= 4 && marks.count <= 8
                && curves.allSatisfy { $0.points.count >= 2 && $0.points.count <= 200 && $0.points.allSatisfy { fine($0) } }
                && marks.allSatisfy { fine($0.at) }
        case .flow:
            let boxes = boxes ?? [], links = links ?? []
            let names = Set(boxes.map(\.id))
            return !boxes.isEmpty && boxes.count <= 12 && links.count <= 20 && names.count == boxes.count
                && Set(boxes.map { [$0.col, $0.row] }).count == boxes.count
                && boxes.allSatisfy { (0...3).contains($0.col) && (0...5).contains($0.row) }
                && links.allSatisfy { names.contains($0.from) && names.contains($0.to) && $0.from != $0.to }
        case .sketch:
            let shapes = shapes ?? []
            return !shapes.isEmpty && shapes.count <= 40 && shapes.allSatisfy { shape in
                guard shape.points.count <= 100, shape.points.allSatisfy({ fine($0, within: 200) }) else { return false }
                return switch shape.type {
                case .circle: shape.points.count == 1 && (0.1...100).contains(shape.r ?? 0)
                case .text: shape.points.count == 1 && shape.label?.isEmpty == false
                case .line, .arrow, .rect, .dimension: shape.points.count == 2
                case .polygon, .curve: shape.points.count >= 3
                }
            }
        }
    }

    // MARK: In an answer

    private static let opening = "<figure>", closing = "</figure>"

    /// An answer in pieces: text, and what stood between the figure marks.
    static func pieces(of answer: String) -> [(text: String, isFigure: Bool)] {
        var found: [(String, Bool)] = []
        var rest = Substring(answer)
        while let start = rest.range(of: opening) {
            found.append((String(rest[..<start.lowerBound]), false))
            rest = rest[start.upperBound...]
            // Without an end the reply was cut off, and what is left is not text for the student.
            guard let end = rest.range(of: closing) else { return found + [(String(rest), true)] }
            found.append((String(rest[..<end.lowerBound]), true))
            rest = rest[end.upperBound...]
        }
        return found + [(String(rest), false)]
    }

    static func isIn(_ answer: String) -> Bool { pieces(of: answer).contains { $0.isFigure && read($0.text) != nil } }

    /// The answer as the AI gets it back: what a figure showed, not how it was written.
    static func described(_ answer: String) -> String {
        guard answer.contains(opening) else { return answer }
        return pieces(of: answer).map { piece in
            guard piece.isFigure else { return piece.text }
            return read(piece.text).map { "(A figure was shown here: \($0.title.prefix(200)))" } ?? ""
        }.joined()
    }

    // MARK: Asking for one

    static let key = "drawFigures"
    static var request: String { String(localized: "Rita det.") }

    /// Whether the student asks for a figure, which works also when Snø does not draw by itself.
    static func isAsked(in message: String) -> Bool {
        let words = Set(message.lowercased().split { !$0.isLetter }.map(String.init))
        return !words.isDisjoint(with: ["rita", "skissa", "draw", "sketch"])
    }

    /// Nil when nothing is to be drawn, which keeps the request as small as before.
    static func rules(for message: String, always: Bool) -> String? {
        let asked = isAsked(in: message)
        guard asked || always else { return nil }
        return "\n\n# Figures\n" + (asked
            ? "The student asks for a figure now. Draw what the message or the latest exchange is about.\n"
            : "Add a figure when it makes the explanation easier to see, such as forces, a course of events or how one "
                + "quantity depends on another. Most answers need none.\n") + format
    }

    private static let format = """
    The app draws the figure from a description. Write at most one in an answer, on lines of its own in the text, before
    the line with ===, as one JSON object between <figure> and </figure>. Nowhere else is JSON allowed in the text.
    Every figure has "kind" and "title", a sentence that says what it shows. Labels are short plain text such as
    "F = 10 kN", in the language of the answer, without LaTeX or backslashes. Use only numbers that you have or that
    follow from the task, and never show in the figure what the student is to work out: write "A = ?" instead.
    The four kinds:
    - beam, for beams with supports and loads. Places are measured from the left end. The app adds the distances.
      {"kind":"beam","title":"...","length":7,"unit":"m","supports":[{"at":0,"type":"pin","label":"A = ?"},{"at":7,"type":"roller","label":"B = ?"}],"loads":[{"type":"force","at":2,"label":"F = 10 kN"}]}
      Supports are pin, roller or fixed. Loads are force, spread (with "to") or moment. "up": true turns a force
      upwards and "counterclockwise": true turns a moment.
    - graph, for how something varies, also shear force and bending moment.
      {"kind":"graph","title":"...","x":"x (m)","y":"M (kNm)","curves":[{"label":"M","points":[[0,0],[2,14.3],[7,0]]}],"marks":[{"at":[2,14.3],"label":"Störst"}]}
      At most 4 curves. Give a bent curve 20 to 40 points. "ticks": false when only the shape matters, not the values.
    - flow, for steps, processes and cycles. Boxes stand in a grid with col 0 to 3 and row 0 to 5, one in each place.
      {"kind":"flow","title":"...","boxes":[{"id":"a","text":"Pump","col":0,"row":0},{"id":"b","text":"Panna","col":1,"row":0}],"links":[{"from":"a","to":"b","label":"vatten"}]}
      Put linked boxes next to each other. Two or three words in a box.
    - sketch, for everything else, such as free body diagrams, sections and geometry. x goes from 0 to 100 to the right
      and y from 0 at the top down to "height", 30 to 80.
      {"kind":"sketch","title":"...","height":50,"shapes":[{"type":"rect","points":[[30,20],[60,40]]},{"type":"arrow","points":[[45,5],[45,20]],"label":"F","color":"load"}]}
      Types: line, arrow (from, to), rect (two corners), circle (centre and "r"), polygon, curve (through the points),
      text, dimension (two ends, with a label). Colours: ink, muted, accent, load. "dashed": true for hidden lines and axes.
      A label stands at the tail of an arrow, in the middle of a rect or circle and beside a line. Leave room around it.
    """
}
