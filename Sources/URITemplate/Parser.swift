import Foundation

// MARK: - Parsed model

/// A parsed URI Template (RFC 6570). The parser is purely syntactic: it
/// follows the section 2 ABNF and does not look at variable values.
public struct ParsedTemplate: Sendable {
    public enum Part: Sendable {
        case literal(String)
        case expression(Expression)
    }

    public let parts: [Part]
    public let template: String

    public var expressions: [Expression] {
        parts.compactMap {
            if case .expression(let e) = $0 { return e }
            return nil
        }
    }
}

/// One `{ ... }` expression.
public struct Expression: Sendable {
    public let op: Operator?
    public let varspecs: [VarSpec]
    /// Character offset of the opening brace in the template.
    public let position: Int
}

/// The expression operator. `nil` (no operator) is simple string expansion.
public enum Operator: Character, Equatable, Sendable {
    case plus = "+"      // +
    case hash = "#"      // #
    case dot = "."       // .
    case slash = "/"     // /
    case semicolon = ";" // ;
    case question = "?"  // ?
    case ampersand = "&" // &

    public init?(character: Character) {
        switch character {
        case "+": self = .plus
        case "#": self = .hash
        case ".": self = .dot
        case "/": self = .slash
        case ";": self = .semicolon
        case "?": self = .question
        case "&": self = .ampersand
        default: return nil
        }
    }
}

/// One variable specifier: a name plus at most one modifier.
public struct VarSpec: Sendable {
    public let name: String
    /// Prefix length (1...9999), if the `:N` modifier is present.
    public let prefix: Int?
    /// Whether the `*` (explode) modifier is present.
    public let explode: Bool

    public var isCompositeModifier: Bool { prefix != nil }
}

// MARK: - Errors

/// A parse error. `position` is the 0-based character offset in the template
/// where the problem was found.
public struct TemplateError: Error, Equatable, Sendable, CustomStringConvertible {
    public enum Kind: Equatable, Sendable {
        case unterminatedExpression
        case unmatchedClosingBrace
        case reservedOperator
        case emptyVariableList
        case emptyVarSpec
        case badVarName
        case badPrefix
        case badModifier
        case badPercentEncoding
    }

    public let kind: Kind
    public let position: Int
    public let template: String

    public var description: String {
        "template error \(kind) at character \(position) in \"\(template)\""
    }
}

// MARK: - Parser

public enum URITemplateParser {

    /// Parses a template. Throws `TemplateError` (with a character position)
    /// if the template does not match the RFC 6570 section 2 grammar.
    public static func parse(_ template: String) throws -> ParsedTemplate {
        let chars = Array(template)
        let n = chars.count
        var parts: [ParsedTemplate.Part] = []
        var literal = ""
        var i = 0

        func flushLiteral() {
            if !literal.isEmpty {
                parts.append(.literal(literal))
                literal = ""
            }
        }

        while i < n {
            let c = chars[i]
            switch c {
            case "{":
                flushLiteral()
                let (expr, next) = try parseExpression(chars: chars, open: i)
                parts.append(.expression(expr))
                i = next
            case "}":
                throw TemplateError(kind: .unmatchedClosingBrace, position: i, template: template)
            case "%":
                guard i + 2 < n, isHex(chars[i + 1]), isHex(chars[i + 2]) else {
                    throw TemplateError(kind: .badPercentEncoding, position: i, template: template)
                }
                literal.append("%")
                literal.append(chars[i + 1])
                literal.append(chars[i + 2])
                i += 3
            default:
                literal.append(c)
                i += 1
            }
        }
        flushLiteral()
        return ParsedTemplate(parts: parts, template: template)
    }

    // Parses the expression starting at `open` (chars[open] == "{").
    // Returns the expression and the index just past the closing brace.
    private static func parseExpression(chars: [Character], open: Int) throws -> (Expression, Int) {
        let n = chars.count
        var close = -1
        var j = open + 1
        while j < n {
            if chars[j] == "}" { close = j; break }
            j += 1
        }
        guard close >= 0 else {
            throw TemplateError(kind: .unterminatedExpression, position: open, template: String(chars))
        }

        let inner = Array(chars[(open + 1)..<close])
        var k = 0

        // Operator (optional).
        var op: Operator? = nil
        if k < inner.count {
            let c = inner[k]
            if let o = Operator(character: c) {
                op = o
                k += 1
            } else if isReservedOperator(c) {
                throw TemplateError(kind: .reservedOperator, position: open + 1 + k, template: String(chars))
            }
        }

        // Variable list: varspec *( "," varspec ).
        let rest = Array(inner[k...])
        guard !rest.isEmpty else {
            throw TemplateError(kind: .emptyVariableList, position: open + 1, template: String(chars))
        }
        let varspecs = try parseVariableList(rest, base: open + 1 + k)
        return (Expression(op: op, varspecs: varspecs, position: open), close + 1)
    }

    private static func parseVariableList(_ rest: [Character], base: Int) throws -> [VarSpec] {
        let template = String(rest)
        // Split on commas, recording each segment's start offset.
        var segments: [(start: Int, chars: [Character])] = []
        var current: [Character] = []
        var segStart = 0
        for (idx, c) in rest.enumerated() {
            if c == "," {
                segments.append((segStart, current))
                current = []
                segStart = idx + 1
            } else {
                current.append(c)
            }
        }
        segments.append((segStart, current))
        guard !segments.isEmpty else {
            throw TemplateError(kind: .emptyVariableList, position: base, template: template)
        }
        var out: [VarSpec] = []
        for seg in segments {
            if seg.chars.isEmpty {
                throw TemplateError(kind: .emptyVarSpec, position: base + seg.start, template: template)
            }
            out.append(try parseVarSpec(seg.chars, base: base + seg.start))
        }
        return out
    }

    private static func parseVarSpec(_ s: [Character], base: Int) throws -> VarSpec {
        let template = String(s)
        let n = s.count
        // The varname ends at the first ":" or "*" (neither is a varname
        // character); the remainder is the modifier (if any).
        var split = n
        for (idx, c) in s.enumerated() where c == ":" || c == "*" {
            split = idx
            break
        }
        let nameChars = Array(s[0..<split])
        let modChars = Array(s[split..<n])

        guard try validateVarName(nameChars, base: base, template: template) else {
            throw TemplateError(kind: .badVarName, position: base, template: template)
        }

        var prefix: Int? = nil
        var explode = false
        if !modChars.isEmpty {
            if modChars[0] == ":" {
                let after = Array(modChars.dropFirst())
                // The prefix number is the run of leading digits.
                var dcount = 0
                while dcount < after.count && after[dcount].isNumber { dcount += 1 }
                let numDigits = Array(after[0..<dcount])
                let trailing = Array(after[dcount...])
                if numDigits.isEmpty || numDigits[0] == "0"
                    || !(1...9999).contains(Int(String(numDigits)) ?? 0) {
                    // Malformed number (empty, leading zero, or out of range).
                    throw TemplateError(kind: .badPrefix, position: base + split, template: template)
                }
                if !trailing.isEmpty {
                    // A valid prefix followed by more text (e.g. ":2*") is a
                    // second modifier, which is not allowed.
                    throw TemplateError(kind: .badModifier, position: base + split, template: template)
                }
                prefix = Int(String(numDigits))
            } else if modChars[0] == "*" && modChars.count == 1 {
                explode = true
            } else {
                throw TemplateError(kind: .badModifier, position: base + split, template: template)
            }
        }
        return VarSpec(name: String(nameChars), prefix: prefix, explode: explode)
    }

    // Validates `varname = varchar *( ["."] varchar )`.
    private static func validateVarName(_ s: [Character], base: Int, template: String) throws -> Bool {
        let n = s.count
        guard n > 0 else { return false }
        var i = 0
        // read one varchar
        i = readVarchar(s, i)
        if i == -1 { return false }
        while i < n {
            if s[i] == "." {
                i += 1
                i = readVarchar(s, i)
            } else {
                i = readVarchar(s, i)
            }
            if i == -1 { return false }
        }
        return true
    }

    // Reads one varchar at `i`. Returns the index just past it, or -1.
    // varchar = ALPHA / DIGIT / "_" / pct-encoded
    private static func readVarchar(_ s: [Character], _ i: Int) -> Int {
        let n = s.count
        guard i < n else { return -1 }
        let c = s[i]
        if c == "%" {
            guard i + 2 < n, isHex(s[i + 1]), isHex(s[i + 2]) else { return -1 }
            return i + 3
        }
        if isASCIIAlnum(c) || c == "_" {
            return i + 1
        }
        return -1
    }

    private static func isASCIIAlnum(_ c: Character) -> Bool {
        (c >= "0" && c <= "9") || (c >= "a" && c <= "z") || (c >= "A" && c <= "Z")
    }

    private static func isHex(_ c: Character) -> Bool {
        (c >= "0" && c <= "9") || (c >= "a" && c <= "f") || (c >= "A" && c <= "F")
    }

    private static func isReservedOperator(_ c: Character) -> Bool {
        switch c {
        case "=", ",", "!", "@", "|": return true
        default: return false
        }
    }
}
