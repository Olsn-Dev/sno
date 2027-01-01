import Foundation

/// The part of LaTeX that Snø is asked to use, parsed into something that can be drawn.
indirect enum MathNode: Equatable, Sendable {
    case symbol(String, italic: Bool)
    case row([MathNode])
    case fraction(MathNode, MathNode)
    case script(MathNode, sub: MathNode?, sup: MathNode?)
    case root(MathNode, index: MathNode?)

    /// On one line, for formulas inside running text and for VoiceOver.
    var linear: String {
        switch self {
        case .symbol(let text, _): text
        case .row(let nodes): nodes.map(\.linear).joined()
        case .fraction(let top, let bottom): "\(top.grouped)/\(bottom.grouped)"
        case .script(let base, let sub, let sup):
            base.linear + (sub.map { "_\($0.grouped)" } ?? "") + (sup.map { "^\($0.grouped)" } ?? "")
        case .root(let content, let index): (index.map { "\($0.grouped)" } ?? "") + "√\(content.grouped)"
        }
    }

    private var grouped: String {
        let text = linear.trimmingCharacters(in: .whitespaces)
        return text.count > 1 && !text.allSatisfy(\.isNumber) ? "(\(text))" : text
    }
}

enum MathMarkup {
    /// Nil when the formula uses something that is not supported, so that it is shown as written
    /// instead of being drawn wrongly.
    static func parse(_ source: String) -> MathNode? {
        var parser = Parser(characters: Array(source))
        guard let nodes = parser.sequence(until: nil), parser.index == parser.characters.count else { return nil }
        return .row(nodes)
    }

    private static let symbols: [String: String] = [
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ε", "zeta": "ζ",
        "eta": "η", "theta": "θ", "kappa": "κ", "lambda": "λ", "mu": "μ", "nu": "ν", "xi": "ξ", "pi": "π",
        "rho": "ρ", "sigma": "σ", "tau": "τ", "phi": "φ", "varphi": "φ", "chi": "χ", "psi": "ψ", "omega": "ω",
        "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Pi": "Π", "Sigma": "Σ", "Phi": "Φ",
        "Psi": "Ψ", "Omega": "Ω", "infty": "∞", "partial": "∂", "nabla": "∇", "int": "∫", "oint": "∮",
        "sum": "∑", "prod": "∏", "circ": "°", "degree": "°", "prime": "′", "ldots": "…", "cdots": "⋯",
        "%": "%", "{": "{", "}": "}",
    ]

    /// Drawn with space around them.
    private static let relations: [String: String] = [
        "cdot": "·", "times": "×", "div": "÷", "pm": "±", "mp": "∓", "approx": "≈", "neq": "≠", "ne": "≠",
        "leq": "≤", "le": "≤", "geq": "≥", "ge": "≥", "ll": "≪", "gg": "≫", "equiv": "≡", "propto": "∝",
        "sim": "∼", "to": "→", "rightarrow": "→", "Rightarrow": "⇒", "implies": "⇒", "Leftrightarrow": "⇔",
    ]

    private static let accents: [String: String] = [
        "dot": "\u{0307}", "ddot": "\u{0308}", "bar": "\u{0304}", "overline": "\u{0305}", "vec": "\u{20D7}",
        "hat": "\u{0302}", "tilde": "\u{0303}",
    ]

    private static let functions: Set = ["sin", "cos", "tan", "arcsin", "arccos", "arctan", "ln", "log", "exp", "max", "min", "lim"]

    private struct Parser {
        let characters: [Character]
        var index = 0

        mutating func sequence(until end: Character?) -> [MathNode]? {
            var nodes: [MathNode] = []
            while index < characters.count {
                let character = characters[index]
                if character == end {
                    index += 1
                    return nodes
                }
                if character == "}" || character == "&" { return nil }
                if character == "_" || character == "^" {
                    index += 1
                    guard let argument = argument() else { return nil }
                    var base = nodes.popLast() ?? .symbol("", italic: false)
                    var sub: MathNode?, sup: MathNode?
                    if case .script(let inner, let oldSub, let oldSup) = base {
                        (base, sub, sup) = (inner, oldSub, oldSup)
                    }
                    if character == "_" { sub = argument } else { sup = argument }
                    nodes.append(.script(base, sub: sub, sup: sup))
                    continue
                }
                guard let node = atom() else { return nil }
                nodes.append(node)
            }
            return end == nil ? nodes : nil
        }

        /// What a command or script applies to: a group in braces or the next single item.
        mutating func argument() -> MathNode? {
            while index < characters.count, characters[index] == " " { index += 1 }
            guard index < characters.count, !"}_^&".contains(characters[index]) else { return nil }
            if characters[index].isNumber {
                defer { index += 1 }
                return .symbol(String(characters[index]), italic: false)
            }
            return atom()
        }

        mutating func atom() -> MathNode? {
            let character = characters[index]
            index += 1
            switch character {
            case "{": return sequence(until: "}").map { .row($0) }
            case "\\": return command()
            case " ", "\n", "\t", "~": return .symbol("", italic: false)
            case "=", "+", "<", ">": return .symbol(" \(character) ", italic: false)
            case "-":
                // A minus between two things gets space around it, a sign does not.
                let previous = characters[..<(index - 1)].last { $0 != " " }
                let binary = previous.map { !"=+-<>({[_^".contains($0) } ?? false
                return .symbol(binary ? " − " : "−", italic: false)
            case "'": return .symbol("′", italic: false)
            default:
                if character.isNumber {
                    var number = String(character)
                    while index < characters.count, characters[index].isNumber || ",.".contains(characters[index]),
                          index + 1 < characters.count || characters[index].isNumber {
                        number.append(characters[index])
                        index += 1
                    }
                    return .symbol(number, italic: false)
                }
                return .symbol(String(character), italic: character.isLetter && character.isASCII)
            }
        }

        mutating func command() -> MathNode? {
            var name = ""
            while index < characters.count, characters[index].isLetter, characters[index].isASCII {
                name.append(characters[index])
                index += 1
            }
            if name.isEmpty {
                guard index < characters.count else { return nil }
                name = String(characters[index])
                index += 1
            }
            if let symbol = MathMarkup.symbols[name] { return .symbol(symbol, italic: false) }
            if let relation = MathMarkup.relations[name] { return .symbol(" \(relation) ", italic: false) }
            if MathMarkup.functions.contains(name) { return .symbol("\(name) ", italic: false) }
            if let mark = MathMarkup.accents[name] {
                guard case .symbol(let text, let italic)? = argument().map(flattened), !text.isEmpty else { return nil }
                return .symbol(String(text.prefix(1)) + mark + text.dropFirst(), italic: italic)
            }
            switch name {
            case "frac", "dfrac", "tfrac":
                guard let top = argument(), let bottom = argument() else { return nil }
                return .fraction(top, bottom)
            case "sqrt":
                var degree: MathNode?
                while index < characters.count, characters[index] == " " { index += 1 }
                if index < characters.count, characters[index] == "[" {
                    index += 1
                    guard let nodes = sequence(until: "]") else { return nil }
                    degree = .row(nodes)
                }
                return argument().map { .root($0, index: degree) }
            case "text", "mathrm", "mathbf", "operatorname", "textrm":
                guard index < characters.count, characters[index] == "{",
                      let close = characters[index...].firstIndex(of: "}") else { return nil }
                let text = String(characters[(index + 1)..<close])
                index = close + 1
                return .symbol(text, italic: false)
            case "left", "right":
                // A full stop stands for "no bracket on this side".
                if index < characters.count, characters[index] == "." { index += 1 }
                return .symbol("", italic: false)
            case ",", ";", ":", " ": return .symbol("\u{2009}", italic: false)
            case "quad", "qquad": return .symbol("\u{2003}", italic: false)
            case "!": return .symbol("", italic: false)
            default: return nil
            }
        }

        private func flattened(_ node: MathNode) -> MathNode {
            if case .row(let nodes) = node, nodes.count == 1 { return flattened(nodes[0]) }
            return node
        }
    }
}

/// An answer split into running text, formulas that stand on their own and figures.
enum AnswerPart: Equatable {
    case text(String)
    case formula(String)
    case figure(Figure)
    /// A figure was meant to be here but could not be read.
    case brokenFigure

    static func split(_ answer: String) -> [AnswerPart] {
        Figure.pieces(of: answer).flatMap { piece in
            piece.isFigure ? [Figure.read(piece.text).map(AnswerPart.figure) ?? .brokenFigure] : formulas(in: piece.text)
        }
    }

    private static func formulas(in text: String) -> [AnswerPart] {
        text.components(separatedBy: "$$").enumerated().compactMap { index, piece in
            let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return index.isMultiple(of: 2) ? .text(readable(trimmed)) : .formula(trimmed)
        }
    }

    /// Formulas written inside a sentence despite the instructions are turned into one line of symbols.
    static func readable(_ text: String) -> String {
        var pieces = text.components(separatedBy: "$")
        // An odd number of pieces means every dollar sign has a partner.
        guard pieces.count % 2 == 1 else { return raised(text) }
        for index in stride(from: 1, to: pieces.count, by: 2) {
            pieces[index] = MathMarkup.parse(pieces[index])?.linear ?? "$\(pieces[index])$"
        }
        return raised(pieces.joined())
    }

    /// Writes a plain exponent such as "h^2" as "h²".
    private static func raised(_ text: String) -> String {
        let digits: [Character: Character] = [
            "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "-": "⁻",
        ]
        var result = text
        while let match = result.range(of: #"\^-?[0-9]+"#, options: .regularExpression) {
            result.replaceSubrange(match, with: String(result[match].dropFirst().compactMap { digits[$0] }))
        }
        return result
    }
}
