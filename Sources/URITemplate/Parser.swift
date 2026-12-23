// MARK: - Parsed model

/// A parsed URI Template (RFC 6570). The parser is purely syntactic: it
/// does not look at variable values.
public struct ParsedTemplate: Hashable, Sendable {
    public enum Part: Hashable, Sendable {
        case literal(String)
        case expression(URITemplate.Expression)
    }

    public let parts: [Part]
    public let template: String

    public var expressions: [URITemplate.Expression] {
        parts.compactMap {
            if case .expression(let e) = $0 { return e }
            return nil
        }
    }
}

extension URITemplate {
    /// One `{ ... }` expression.
    public struct Expression: Hashable, Sendable {
        public let op: Operator?
        public let varspecs: [VarSpec]
        /// Offset of the opening brace in the template, in Unicode code points.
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
}

/// One variable specifier: a name plus at most one modifier.
public struct VarSpec: Hashable, Sendable {
    public let name: String
    /// Prefix length (1...9999), if the `:N` modifier is present.
    public let prefix: Int?
    /// Whether the `*` (explode) modifier is present.
    public let explode: Bool

    public var isCompositeModifier: Bool { prefix != nil }
}

// MARK: - Errors

/// A parse error. `position` is the 0-based offset in `template` where the
/// problem was found, counted in Unicode code points.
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

    /// Parses a template. Throws `TemplateError` (with the position) if an
    /// expression does not match the RFC 6570 section 2 grammar, or if the
    /// text outside expressions holds a stray `}` or an incomplete `%XX`.
    ///
    /// Other characters the grammar leaves out of literals (such as a space
    /// or `"`) are accepted, and percent-encoded by expansion.
    public static func parse(_ template: String) throws -> ParsedTemplate {
        // The grammar is defined over code points. Swift `Character`s would
        // hide a brace that a combining mark follows.
        var parser = TemplateScanner(template)
        return try parser.parse()
    }
}

/// Walks the Unicode scalars of one template.
private struct TemplateScanner {
    let template: String
    let scalars: [Unicode.Scalar]

    init(_ template: String) {
        self.template = template
        self.scalars = Array(template.unicodeScalars)
    }

    func error(_ kind: TemplateError.Kind, _ position: Int) -> TemplateError {
        TemplateError(kind: kind, position: position, template: template)
    }

    func text(_ range: Range<Int>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars[range])
        return String(view)
    }

    mutating func parse() throws -> ParsedTemplate {
        var parts: [ParsedTemplate.Part] = []
        var literalStart = 0
        var i = 0
        while i < scalars.count {
            switch scalars[i] {
            case "{":
                if literalStart < i { parts.append(.literal(text(literalStart..<i))) }
                guard let close = scalars[i...].firstIndex(of: "}") else {
                    throw error(.unterminatedExpression, i)
                }
                parts.append(.expression(try parseExpression(open: i, close: close)))
                i = close + 1
                literalStart = i
            case "}":
                throw error(.unmatchedClosingBrace, i)
            case "%":
                guard isTriplet(at: i, end: scalars.count) else { throw error(.badPercentEncoding, i) }
                i += 3
            default:
                i += 1
            }
        }
        if literalStart < i { parts.append(.literal(text(literalStart..<i))) }
        return ParsedTemplate(parts: parts, template: template)
    }

    /// expression = "{" [ operator ] variable-list "}"
    func parseExpression(open: Int, close: Int) throws -> URITemplate.Expression {
        var start = open + 1
        var op: URITemplate.Operator?
        if start < close {
            if let found = URITemplate.Operator(character: Character(scalars[start])) {
                op = found
                start += 1
            } else if "=,!@|".unicodeScalars.contains(scalars[start]) {
                throw error(.reservedOperator, start)
            }
        }
        guard start < close else { throw error(.emptyVariableList, open + 1) }

        var varspecs: [VarSpec] = []
        while true {
            let end = scalars[start..<close].firstIndex(of: ",") ?? close
            if start == end { throw error(.emptyVarSpec, start) }
            varspecs.append(try parseVarSpec(start..<end))
            if end == close { break }
            start = end + 1
        }
        return URITemplate.Expression(op: op, varspecs: varspecs, position: open)
    }

    /// varspec = varname [ ":" max-length / "*" ]
    func parseVarSpec(_ range: Range<Int>) throws -> VarSpec {
        let nameEnd = scalars[range].firstIndex { $0 == ":" || $0 == "*" } ?? range.upperBound
        guard isVarName(range.lowerBound..<nameEnd) else { throw error(.badVarName, range.lowerBound) }
        let name = text(range.lowerBound..<nameEnd)
        if nameEnd == range.upperBound { return VarSpec(name: name, prefix: nil, explode: false) }

        let argument = scalars[(nameEnd + 1)..<range.upperBound]
        if scalars[nameEnd] == "*" {
            guard argument.isEmpty else { throw error(.badModifier, nameEnd) }
            return VarSpec(name: name, prefix: nil, explode: true)
        }
        // max-length = %x31-39 0*3DIGIT ; 1 to 9999
        let digits = argument.prefix { ("0"..."9").contains($0) }
        guard let first = digits.first, first != "0", digits.count <= 4 else {
            throw error(.badPrefix, nameEnd)
        }
        // A valid length followed by more text, as in ":2*", is a second
        // modifier, which is not allowed.
        guard digits.count == argument.count else { throw error(.badModifier, nameEnd) }
        let length = digits.reduce(0) { $0 * 10 + Int($1.value - 0x30) }
        return VarSpec(name: name, prefix: length, explode: false)
    }

    /// varname = varchar *( ["."] varchar )
    func isVarName(_ range: Range<Int>) -> Bool {
        var i = range.lowerBound
        while true {
            // varchar = ALPHA / DIGIT / "_" / pct-encoded
            guard i < range.upperBound else { return false }
            if isTriplet(at: i, end: range.upperBound) {
                i += 3
            } else if isNameCharacter(scalars[i]) {
                i += 1
            } else {
                return false
            }
            if i == range.upperBound { return true }
            if scalars[i] == "." { i += 1 }
        }
    }

    func isTriplet(at i: Int, end: Int) -> Bool {
        i + 2 < end && scalars[i] == "%" && isHex(scalars[i + 1]) && isHex(scalars[i + 2])
    }

    func isNameCharacter(_ s: Unicode.Scalar) -> Bool {
        switch s {
        case "a"..."z", "A"..."Z", "0"..."9", "_": return true
        default: return false
        }
    }

    func isHex(_ s: Unicode.Scalar) -> Bool {
        switch s {
        case "0"..."9", "a"..."f", "A"..."F": return true
        default: return false
        }
    }
}
