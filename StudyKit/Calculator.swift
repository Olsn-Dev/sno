import Foundation

/// Checks Claude's arithmetic. Returns nil for anything it does not fully understand.
enum Calculator {
    static func value(of expression: String) -> Double? {
        var parser = Parser(characters: Array(expression.replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "·", with: "*")
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "π", with: "pi")
            .filter { !$0.isWhitespace }))
        guard expression.count < 500, let result = parser.sum(), parser.index == parser.characters.count,
              result.isFinite else { return nil }
        return result
    }

    private struct Parser {
        let characters: [Character]
        var index = 0
        var depth = 0

        mutating func take(_ character: Character) -> Bool {
            guard index < characters.count, characters[index] == character else { return false }
            index += 1
            return true
        }

        mutating func sum() -> Double? {
            depth += 1
            defer { depth -= 1 }
            guard depth < 40, var result = product() else { return nil }
            while true {
                if take("+") {
                    guard let next = product() else { return nil }
                    result += next
                } else if take("-") {
                    guard let next = product() else { return nil }
                    result -= next
                } else {
                    return result
                }
            }
        }

        mutating func product() -> Double? {
            guard var result = signed() else { return nil }
            while true {
                if take("*") {
                    guard let next = signed() else { return nil }
                    result *= next
                } else if take("/") {
                    guard let next = signed() else { return nil }
                    result /= next
                } else {
                    return result
                }
            }
        }

        mutating func signed() -> Double? {
            var negative = false
            while index < characters.count, "+-".contains(characters[index]) {
                if characters[index] == "-" { negative.toggle() }
                index += 1
            }
            guard var result = atom() else { return nil }
            if take("^") {
                depth += 1
                defer { depth -= 1 }
                guard depth < 40, let exponent = signed() else { return nil }
                result = pow(result, exponent)
            }
            return negative ? -result : result
        }

        mutating func atom() -> Double? {
            if take("(") {
                let inner = sum()
                return take(")") ? inner : nil
            }
            var name = ""
            while index < characters.count, characters[index].isLetter {
                name.append(characters[index])
                index += 1
            }
            if !name.isEmpty {
                if name == "pi" { return .pi }
                if name == "e" { return M_E }
                let functions: [String: (Double) -> Double] = [
                    "sqrt": { sqrt($0) }, "ln": { log($0) }, "log": { log10($0) }, "exp": { exp($0) },
                    "sin": { sin($0) }, "cos": { cos($0) }, "tan": { tan($0) },
                ]
                guard let function = functions[name], take("("), let inner = sum(), take(")") else { return nil }
                return function(inner)
            }
            var number = ""
            while index < characters.count, characters[index].isASCII, characters[index].isNumber || characters[index] == "." {
                number.append(characters[index])
                index += 1
            }
            return Double(number)
        }
    }
}
