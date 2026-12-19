import Foundation

enum Calculator {
    /// Returns a value when the input looks like a math expression.
    static func evaluateIfExpression(_ raw: String) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.count <= 200 else { return nil }
        if s.hasPrefix("=") {
            s.removeFirst()
            s = s.trimmingCharacters(in: .whitespaces)
        }
        guard !s.isEmpty else { return nil }
        guard s.contains(where: { $0.isNumber }) else { return nil }

        let hasOperator = s.contains(where: { "+-*/%^".contains($0) })
        let hasIdentifier = s.contains(where: { $0.isLetter })
        guard hasOperator || hasIdentifier else { return nil }

        var parser = ExpressionParser(s)
        guard let value = try? parser.evaluate(), value.isFinite else { return nil }
        return value
    }

    // 格式化器创建成本不低，而计算器每次按键都会格式化一次，复用即可。
    private static let integerFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        return f
    }()

    private static let decimalFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 8
        f.minimumFractionDigits = 0
        return f
    }()

    static func format(_ value: Double) -> String {
        if abs(value) >= 1e15 || (abs(value) > 0 && abs(value) < 1e-9) {
            return String(format: "%.6e", value)
        }
        if abs(value.rounded() - value) < 1e-9 {
            return integerFormatter.string(from: NSNumber(value: value.rounded()))
                ?? String(Int(value.rounded()))
        }
        return decimalFormatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

private struct ExpressionParser {
    private enum ParseError: Error { case invalid }

    private let chars: [Character]
    private var index = 0

    init(_ source: String) {
        chars = Array(source.lowercased())
    }

    mutating func evaluate() throws -> Double {
        let value = try parseExpression()
        skipSpaces()
        guard index == chars.count else { throw ParseError.invalid }
        return value
    }

    // expression := term (('+'|'-') term)*
    private mutating func parseExpression() throws -> Double {
        var value = try parseTerm()
        while true {
            skipSpaces()
            if match("+") {
                value += try parseTerm()
            } else if match("-") {
                value -= try parseTerm()
            } else {
                break
            }
        }
        return value
    }

    // term := unary (('*'|'/'|'%') unary)*
    private mutating func parseTerm() throws -> Double {
        var value = try parseUnary()
        while true {
            skipSpaces()
            if match("*") {
                value *= try parseUnary()
            } else if match("/") {
                let rhs = try parseUnary()
                value /= rhs
            } else if match("%") {
                value = value.truncatingRemainder(dividingBy: try parseUnary())
            } else {
                break
            }
        }
        return value
    }

    // unary := ('-'|'+') unary | power
    private mutating func parseUnary() throws -> Double {
        skipSpaces()
        if match("-") { return -(try parseUnary()) }
        if match("+") { return try parseUnary() }
        return try parsePower()
    }

    // power := primary ('^' unary)?   (right associative)
    private mutating func parsePower() throws -> Double {
        let base = try parsePrimary()
        skipSpaces()
        if match("^") {
            return pow(base, try parseUnary())
        }
        return base
    }

    private mutating func parsePrimary() throws -> Double {
        skipSpaces()
        guard index < chars.count else { throw ParseError.invalid }

        if match("(") {
            let v = try parseExpression()
            skipSpaces()
            guard match(")") else { throw ParseError.invalid }
            return try applyPercentIfNeeded(v)
        }

        if chars[index].isNumber || chars[index] == "." {
            return try applyPercentIfNeeded(parseNumber())
        }

        if chars[index].isLetter {
            let name = parseIdentifier()
            switch name {
            case "pi": return try applyPercentIfNeeded(Double.pi)
            case "e": return try applyPercentIfNeeded(M_E)
            case "tau": return try applyPercentIfNeeded(Double.pi * 2)
            case "sqrt", "sin", "cos", "tan", "asin", "acos", "atan",
                 "log", "ln", "abs", "floor", "ceil", "round", "exp":
                skipSpaces()
                guard match("(") else { throw ParseError.invalid }
                let arg = try parseExpression()
                skipSpaces()
                guard match(")") else { throw ParseError.invalid }
                let value: Double
                switch name {
                case "sqrt": value = sqrt(arg)
                case "sin": value = sin(arg)
                case "cos": value = cos(arg)
                case "tan": value = tan(arg)
                case "asin": value = asin(arg)
                case "acos": value = acos(arg)
                case "atan": value = atan(arg)
                case "log": value = log10(arg)
                case "ln": value = log(arg)
                case "abs": value = abs(arg)
                case "floor": value = floor(arg)
                case "ceil": value = ceil(arg)
                case "round": value = arg.rounded()
                case "exp": value = exp(arg)
                default: throw ParseError.invalid
                }
                return try applyPercentIfNeeded(value)
            default:
                throw ParseError.invalid
            }
        }

        throw ParseError.invalid
    }

    private mutating func applyPercentIfNeeded(_ value: Double) throws -> Double {
        skipSpaces()
        if match("%") { return value / 100 }
        return value
    }

    private mutating func parseNumber() -> Double {
        var s = ""
        var hasDot = false
        while index < chars.count {
            let ch = chars[index]
            if ch.isNumber {
                s.append(ch)
                index += 1
            } else if ch == ".", !hasDot {
                hasDot = true
                s.append(ch)
                index += 1
            } else {
                break
            }
        }
        return Double(s) ?? 0
    }

    private mutating func parseIdentifier() -> String {
        var s = ""
        while index < chars.count, chars[index].isLetter {
            s.append(chars[index])
            index += 1
        }
        return s
    }

    private func peek() -> Character? {
        index < chars.count ? chars[index] : nil
    }

    @discardableResult
    private mutating func match(_ ch: Character) -> Bool {
        skipSpaces()
        if peek() == ch {
            index += 1
            return true
        }
        return false
    }

    private mutating func skipSpaces() {
        while index < chars.count, chars[index] == " " { index += 1 }
    }
}
