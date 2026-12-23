import Foundation

/// A JSON value that preserves object key order.
///
/// `JSONSerialization` decodes objects into `NSDictionary`, which does not
/// keep key order. The uritemplate-test suite's expected results for
/// associative-array variables depend on the order the keys appear in the
/// JSON file (the reference implementations preserve insertion order), so
/// the harness parses the suite files with this small ordered parser
/// instead. `URITemplate.Value.values(from:)` uses it to keep every digit of a number.
enum JSONValue {
    /// An object with its keys in file order.
    case object([(String, JSONValue)])
    case array([JSONValue])
    case string(String)
    /// A number, as written.
    case number(String)
    case bool(Bool)
    case null

    var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    var arrayValue: [JSONValue]? {
        if case .array(let a) = self { return a }
        return nil
    }

    var objectValue: [(String, JSONValue)]? {
        if case .object(let o) = self { return o }
        return nil
    }

    var numberValue: Double? {
        if case .number(let n) = self { return Double(n) }
        return nil
    }
}

/// Minimal recursive-descent JSON parser that keeps object key order.
/// Handles exactly the JSON grammar (objects, arrays, strings with escapes,
/// numbers, booleans, null). Throws `JSONError` on malformed input.
enum JSONError: Error, Equatable {
    case tooDeep
    case unexpectedEOF
    case unexpectedCharacter(Unicode.Scalar)
    case badString
    case badNumber
    case trailingData
}

struct OrderedJSONParser {
    // Unicode scalars, not `Character`s: a combining mark after a quote
    // would otherwise hide the quote.
    private let chars: [Unicode.Scalar]
    private var pos = 0
    private var depth = 0

    /// The deepest array/object nesting accepted before `JSONError.tooDeep`.
    static let maxDepth = 256

    init(_ s: String) {
        chars = Array(s.unicodeScalars)
    }

    mutating func parse() throws -> JSONValue {
        let v = try parseValue()
        skipWS()
        guard pos == chars.count else { throw JSONError.trailingData }
        return v
    }

    private mutating func skipWS() {
        while pos < chars.count, [" ", "\n", "\r", "\t"].contains(chars[pos]) { pos += 1 }
    }

    private mutating func parseValue() throws -> JSONValue {
        depth += 1
        defer { depth -= 1 }
        guard depth <= Self.maxDepth else { throw JSONError.tooDeep }
        skipWS()
        guard pos < chars.count else { throw JSONError.unexpectedEOF }
        switch chars[pos] {
        case "{": return try parseObject()
        case "[": return try parseArray()
        case "\"": return .string(try parseString())
        case "t": try expectLiteral("true"); return .bool(true)
        case "f": try expectLiteral("false"); return .bool(false)
        case "n": try expectLiteral("null"); return .null
        default: return try parseNumber()
        }
    }

    private mutating func parseObject() throws -> JSONValue {
        pos += 1 // {
        var entries: [(String, JSONValue)] = []
        skipWS()
        if pos < chars.count, chars[pos] == "}" {
            pos += 1
            return .object(entries)
        }
        while true {
            skipWS()
            guard pos < chars.count, chars[pos] == "\"" else {
                throw JSONError.badString
            }
            let key = try parseString()
            skipWS()
            guard pos < chars.count else { throw JSONError.unexpectedEOF }
            guard chars[pos] == ":" else {
                throw JSONError.unexpectedCharacter(chars[pos])
            }
            pos += 1
            let value = try parseValue()
            entries.append((key, value))
            skipWS()
            guard pos < chars.count else { throw JSONError.unexpectedEOF }
            if chars[pos] == "," {
                pos += 1
            } else if chars[pos] == "}" {
                pos += 1
                break
            } else {
                throw JSONError.unexpectedCharacter(chars[pos])
            }
        }
        return .object(entries)
    }

    private mutating func parseArray() throws -> JSONValue {
        pos += 1 // [
        var items: [JSONValue] = []
        skipWS()
        if pos < chars.count, chars[pos] == "]" {
            pos += 1
            return .array(items)
        }
        while true {
            let v = try parseValue()
            items.append(v)
            skipWS()
            guard pos < chars.count else { throw JSONError.unexpectedEOF }
            if chars[pos] == "," {
                pos += 1
            } else if chars[pos] == "]" {
                pos += 1
                break
            } else {
                throw JSONError.unexpectedCharacter(chars[pos])
            }
        }
        return .array(items)
    }

    private mutating func parseString() throws -> String {
        pos += 1 // opening quote
        var out = String.UnicodeScalarView()
        while true {
            guard pos < chars.count else { throw JSONError.unexpectedEOF }
            let c = chars[pos]
            pos += 1
            if c == "\"" { break }
            if c == "\\" {
                guard pos < chars.count else { throw JSONError.unexpectedEOF }
                let esc = chars[pos]
                pos += 1
                switch esc {
                case "\"": out.append("\"")
                case "\\": out.append("\\")
                case "/": out.append("/")
                case "b": out.append("\u{08}")
                case "f": out.append("\u{0C}")
                case "n": out.append("\n")
                case "r": out.append("\r")
                case "t": out.append("\t")
                case "u":
                    var code = try parseHex4()
                    if (0xD800...0xDBFF).contains(code) {
                        // A high surrogate must be followed by \uDC00-\uDFFF.
                        guard pos + 1 < chars.count, chars[pos] == "\\", chars[pos + 1] == "u" else {
                            throw JSONError.badString
                        }
                        pos += 2
                        let low = try parseHex4()
                        guard (0xDC00...0xDFFF).contains(low) else { throw JSONError.badString }
                        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                    }
                    guard let scalar = UnicodeScalar(code) else { throw JSONError.badString }
                    out.append(scalar)
                default: throw JSONError.badString
                }
            } else {
                out.append(c)
            }
        }
        return String(out)
    }

    private mutating func parseHex4() throws -> UInt32 {
        guard pos + 4 <= chars.count else { throw JSONError.badString }
        let hex = chars[pos..<pos + 4]
        // `UInt32(_:radix:)` alone would also accept a sign (`\u+041`).
        guard hex.allSatisfy({ $0.properties.isASCIIHexDigit }),
              let code = UInt32(text(hex), radix: 16) else { throw JSONError.badString }
        pos += 4
        return code
    }

    private mutating func parseNumber() throws -> JSONValue {
        let start = pos
        if pos < chars.count, chars[pos] == "-" { pos += 1 }
        skipDigits()
        if pos < chars.count, chars[pos] == "." {
            pos += 1
            skipDigits()
        }
        if pos < chars.count, chars[pos] == "e" || chars[pos] == "E" {
            pos += 1
            if pos < chars.count, chars[pos] == "+" || chars[pos] == "-" { pos += 1 }
            skipDigits()
        }
        let digits = text(chars[start..<pos])
        guard Double(digits) != nil else { throw JSONError.badNumber }
        return .number(digits)
    }

    private mutating func skipDigits() {
        while pos < chars.count, ("0"..."9").contains(chars[pos]) { pos += 1 }
    }

    private func text(_ slice: ArraySlice<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: slice)
        return String(view)
    }

    private mutating func expectLiteral(_ lit: String) throws {
        let end = pos + lit.count
        guard end <= chars.count,
              text(chars[pos..<end]) == lit else {
            throw JSONError.badString
        }
        pos = end
    }
}
