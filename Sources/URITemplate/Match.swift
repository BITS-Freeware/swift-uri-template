// Reverse expansion: match a URI against a template and recover the
// variable values that would expand to it.
//
// The engine walks the template parts left to right, consuming the URI.
// Literals are matched verbatim (after the same percent-encoding expansion
// applies to them). Expressions are bounded by what follows: a literal, the
// end of the URI, or — when two expressions are adjacent — the following
// expression's operator prefix, which is usable as a boundary only when the
// current expression would percent-encode that character. Otherwise the
// template is ambiguous and matching throws.

import Foundation

/// Walks a template against a URI and recovers the variable values.
struct MatchEngine {
    let template: URITemplate
    let uri: String

    // The URI as a character array; the cursor is an index into it.
    private let chars: [Character]

    init(template: URITemplate, uri: String) {
        self.template = template
        self.uri = uri
        self.chars = Array(uri)
    }

    /// Runs the match. Returns the recovered values, or `nil` when the URI
    /// does not match the template. Throws `MatchError.ambiguousTemplate`
    /// when the template's expressions cannot be separated.
    func run() throws -> [String: Value]? {
        let parts = template.parsed.parts
        var values: [String: Value] = [:]
        var cursor = 0

        for (i, part) in parts.enumerated() {
            switch part {
            case .literal(let lit):
                let encoded = percentEncode(lit, keepReserved: true, keepTriplets: true)
                guard matchLiteral(encoded, at: &cursor) else { return nil }

            case .expression(let expr):
                let (encoded, isEmpty) = try consumeExpression(expr, index: i, parts: parts, cursor: &cursor)
                try bind(expr, encoded: encoded, isEmpty: isEmpty, into: &values)
            }
        }

        // The URI must be fully consumed.
        guard cursor == chars.count else { return nil }
        return values
    }

    // MARK: - Literals

    /// Checks that the encoded literal occurs at `cursor` and advances past it.
    private func matchLiteral(_ encoded: String, at cursor: inout Int) -> Bool {
        let e = Array(encoded)
        guard cursor + e.count <= chars.count else { return false }
        for (j, c) in e.enumerated() where chars[cursor + j] != c {
            return false
        }
        cursor += e.count
        return true
    }

    // MARK: - Expression boundaries

    /// Determines the encoded substring an expression produced and advances
    /// the cursor past it.
    private func consumeExpression(
        _ expr: Expression,
        index: Int,
        parts: [ParsedTemplate.Part],
        cursor: inout Int
    ) throws -> (encoded: String, isEmpty: Bool) {
        let end: Int
        switch nextPart(after: index, in: parts) {
        case .literal(let lit):
            let encoded = percentEncode(lit, keepReserved: true, keepTriplets: true)
            guard let found = findLiteral(encoded, from: cursor) else { return ("", true) }
            end = found

        case .expression(let next):
            guard let delim = safeDelimiter(for: expr, next: next) else {
                throw MatchError.ambiguousTemplate(template.template)
            }
            guard let found = findChar(delim, from: cursor) else { return ("", true) }
            end = found

        case .none:
            end = chars.count
        }

        let encoded = String(chars[cursor..<end])
        cursor = end
        return (encoded, encoded.isEmpty)
    }

    private func nextPart(after i: Int, in parts: [ParsedTemplate.Part]) -> ParsedTemplate.Part? {
        i + 1 < parts.count ? parts[i + 1] : nil
    }

    // The next expression's operator prefix character, when it is a safe
    // boundary for the current expression. `+` and the default operator add
    // no prefix character to their output, so they provide no boundary. Of
    // the prefixed operators, only `.` uses an unreserved prefix character;
    // the rest (`#`, `/`, `;`, `?`, `&`) use reserved ones. We treat an
    // unreserved prefix as a safe boundary and a reserved one as ambiguous
    // (see docs/MATCHING.md).
    private func safeDelimiter(for current: Expression, next: Expression) -> Character? {
        guard let op = next.op else { return nil }
        let c = op.rawValue
        return isUnreserved(c.asciiValue ?? 0) ? c : nil
    }

    // MARK: - Finding boundaries

    /// Finds the encoded literal in the URI at or after `from`. Returns the
    /// index of its first character, or `nil`.
    private func findLiteral(_ encoded: String, from: Int) -> Int? {
        let e = Array(encoded)
        guard !e.isEmpty else { return from }
        var i = from
        while i + e.count <= chars.count {
            var ok = true
            for (j, c) in e.enumerated() where chars[i + j] != c {
                ok = false
                break
            }
            if ok { return i }
            i += 1
        }
        return nil
    }

    /// Finds the first occurrence of `c` in the URI at or after `from`.
    private func findChar(_ c: Character, from: Int) -> Int? {
        var i = from
        while i < chars.count {
            if chars[i] == c { return i }
            i += 1
        }
        return nil
    }

    // MARK: - Binding values

    /// Parses an expression's encoded output back into variable values.
    private func bind(_ expr: Expression, encoded: String, isEmpty: Bool, into values: inout [String: Value]) throws {
        if isEmpty {
            for vs in expr.varspecs { values[vs.name] = .undefined }
            return
        }

        let keepReserved: Bool
        switch expr.op {
        case .plus, .hash: keepReserved = true
        default: keepReserved = false
        }

        // Strip the operator prefix from the encoded output.
        var body = encoded
        switch expr.op {
        case .hash:
            if body.hasPrefix("#") { body.removeFirst() }
        case .dot:
            if body.hasPrefix(".") { body.removeFirst() }
        case .slash:
            if body.hasPrefix("/") { body.removeFirst() }
        case .semicolon:
            if body.hasPrefix(";") { body.removeFirst() }
        case .question:
            if body.hasPrefix("?") { body.removeFirst() }
        case .ampersand:
            if body.hasPrefix("&") { body.removeFirst() }
        case nil, .plus:
            break
        }

        // Split the body into pieces on the operator's separator.
        let separator: String
        switch expr.op {
        case nil, .plus, .hash: separator = ","
        case .dot: separator = "."
        case .slash: separator = "/"
        case .semicolon: separator = ";"
        case .question, .ampersand: separator = "&"
        }

        let pieces = splitOn(separator, body)

        // Distribute the pieces across the expression's varspecs.
        try distribute(pieces: pieces, varspecs: expr.varspecs, op: expr.op, keepReserved: keepReserved, into: &values)
    }

    /// Maps pieces back onto the varspecs, decoding each into a Value.
    private func distribute(pieces: [String], varspecs: [VarSpec], op: Operator?, keepReserved: Bool, into values: inout [String: Value]) throws {
        if varspecs.count == 1 {
            let vs = varspecs[0]
            values[vs.name] = try decodeSingle(pieces, vs: vs, op: op, keepReserved: keepReserved)
            return
        }

        // Multiple varspecs: one piece each (simple values only).
        guard pieces.count == varspecs.count else {
            throw MatchError.ambiguousTemplate(template.template)
        }
        for (piece, vs) in zip(pieces, varspecs) {
            values[vs.name] = decodeNamed(piece, vs: vs, keepReserved: keepReserved)
        }
    }

    // Decodes the pieces for a single varspec into one Value.
    private func decodeSingle(_ pieces: [String], vs: VarSpec, op: Operator?, keepReserved: Bool) throws -> Value {
        // For named operators the pieces carry `name=value`; the value is
        // what follows the `=` (or empty).
        if op == .semicolon || op == .question || op == .ampersand {
            // Each piece is `name=value`. For a list, every name is the
            // varspec name; for an assoc, the names are the assoc keys.
            let names = pieces.map { piece -> String in
                if let eq = piece.firstIndex(of: "=") {
                    return String(piece[piece.startIndex..<eq])
                }
                return ""
            }
            let allSameName = !names.isEmpty && names.allSatisfy { $0 == names[0] }
            if vs.explode {
                if allSameName {
                    // A list (or a single string): one `name=value` piece per
                    // item. A single piece is a plain string value.
                    let valueParts = pieces.map { piece -> String in
                        if let eq = piece.firstIndex(of: "=") {
                            return String(piece[piece.index(after: eq)...])
                        }
                        return ""
                    }
                    if valueParts.count == 1 {
                        return .string(percentDecode(valueParts[0]))
                    }
                    return .list(valueParts.map { percentDecode($0) })
                }
                // An assoc: the names are the assoc keys.
                let entries = pieces.map { piece -> AssocEntry in
                    if let eq = piece.firstIndex(of: "=") {
                        return AssocEntry(name: String(piece[piece.startIndex..<eq]), value: String(piece[piece.index(after: eq)...]))
                    }
                    return AssocEntry(name: piece, value: "")
                }
                return .assoc(entries)
            }
            // Non-explode: the single piece holds comma-joined values.
            let valueParts = pieces.map { piece -> String in
                if let eq = piece.firstIndex(of: "=") {
                    return String(piece[piece.index(after: eq)...])
                }
                return ""
            }
            let joined = valueParts.joined(separator: ",")
            return decodeComposite(joined, vs: vs, keepReserved: keepReserved)
        }

        // Positional operators: the pieces are the individual items.
        if pieces.count == 1 {
            // For `.` and `/` the operator separator is not a comma, so a
            // non-explode composite (list or assoc) arrives as a single
            // comma-joined piece; split it back into items. For the
            // comma-separated operators (default, `+`, `#`) a single piece
            // is a plain string value.
            if !vs.explode && (op == .dot || op == .slash) {
                return decodeComposite(pieces[0], vs: vs, keepReserved: keepReserved)
            }
            return decodeValue(pieces[0], vs: vs, keepReserved: keepReserved)
        }
        // Multiple pieces: a list (or assoc) value.
        let items = pieces.map { percentDecode($0) }
        if vs.explode {
            // Explode: assoc renders as `name=value` items, a list as bare
            // items. Distinguish by the presence of `=`.
            let hasEq = items.contains { $0.contains("=") }
            if hasEq {
                let entries = items.map { item -> AssocEntry in
                    if let eq = item.firstIndex(of: "=") {
                        return AssocEntry(name: String(item[item.startIndex..<eq]), value: String(item[item.index(after: eq)...]))
                    }
                    return AssocEntry(name: item, value: "")
                }
                return .assoc(entries)
            }
            return .list(items)
        }
        // Non-explode: a list of n items and an assoc of m entries both
        // render as comma-joined items (n items, or 2m items). An odd count
        // can only be a list; an even count is ambiguous, so we read it as
        // an assoc (the common case) when it pairs cleanly, else a list.
        if items.count.isMultiple(of: 2) && items.count > 2 {
            let entries = stride(from: 0, to: items.count, by: 2).map { i -> AssocEntry in
                AssocEntry(name: items[i], value: items[i + 1])
            }
            return .assoc(entries)
        }
        return .list(items)
    }

    // Decodes a `name=value` piece (named operators) into a string value.
    private func decodeNamed(_ piece: String, vs: VarSpec, keepReserved: Bool) -> Value {
        let valuePart: String
        if let eq = piece.firstIndex(of: "=") {
            valuePart = String(piece[piece.index(after: eq)...])
        } else {
            valuePart = ""
        }
        return decodeValue(valuePart, vs: vs, keepReserved: keepReserved)
    }

    // Decodes an encoded string into a Value, honoring the prefix modifier.
    private func decodeValue(_ encoded: String, vs: VarSpec, keepReserved: Bool) -> Value {
        let decoded = percentDecode(encoded)
        if let prefix = vs.prefix {
            return .string(String(decoded.prefix(prefix)))
        }
        return .string(decoded)
    }

    // Decodes a comma-joined composite (non-explode list or assoc) into a
    // Value.
    private func decodeComposite(_ joined: String, vs: VarSpec, keepReserved: Bool) -> Value {
        // Split on commas that are not part of a percent-encoded triplet.
        let items = splitOnCommas(joined)
        if items.count == 1 {
            // A single item is a plain string value.
            return .string(percentDecode(items[0]))
        }
        if items.count.isMultiple(of: 2) && items.count > 2 {
            // Likely an assoc array: name,value,name,value,...
            let entries = stride(from: 0, to: items.count, by: 2).map { i -> AssocEntry in
                AssocEntry(name: percentDecode(items[i]), value: percentDecode(items[i + 1]))
            }
            return .assoc(entries)
        }
        return .list(items.map { percentDecode($0) })
    }

    // Splits on commas, ignoring commas inside percent-encoded triplets.
    private func splitOnCommas(_ s: String) -> [String] {
        splitOn(",", s)
    }

    // Splits `s` on the separator character, treating percent-encoded
    // triplets (`%XX`) as opaque so a separator inside a triplet does not
    // split. Empty subsequences are kept.
    private func splitOn(_ sep: String, _ s: String) -> [String] {
        let sepByte = sep.utf8.first!
        let bytes = Array(s.utf8)
        var out: [String] = []
        var current = Data()
        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if b == sepByte {
                out.append(String(decoding: current, as: UTF8.self))
                current = Data()
                i += 1
            } else if b == 0x25, i + 2 < bytes.count, isHexDigit(bytes[i + 1]), isHexDigit(bytes[i + 2]) {
                current.append(contentsOf: [bytes[i], bytes[i + 1], bytes[i + 2]])
                i += 3
            } else {
                current.append(b)
                i += 1
            }
        }
        out.append(String(decoding: current, as: UTF8.self))
        return out
    }
}

// MARK: - Percent-decoding

/// Reverses percent-encoding: `%XX` (hex) becomes the byte, everything else
/// is kept as-is.
func percentDecode(_ s: String) -> String {
    let bytes = Array(s.utf8)
    var out = Data()
    var i = 0
    while i < bytes.count {
        let b = bytes[i]
        if b == 0x25, i + 2 < bytes.count, isHexDigit(bytes[i + 1]), isHexDigit(bytes[i + 2]) {
            let hi = hexValue(bytes[i + 1])!
            let lo = hexValue(bytes[i + 2])!
            out.append(hi * 16 + lo)
            i += 3
            continue
        }
        out.append(b)
        i += 1
    }
    return String(decoding: out, as: UTF8.self)
}

/// The numeric value of an ASCII hex digit, or `nil` if not a hex digit.
func hexValue(_ b: UInt8) -> UInt8? {
    switch b {
    case 0x30...0x39: return b - 0x30   // '0'...'9'
    case 0x41...0x46: return b - 0x41 + 10 // 'A'...'F'
    case 0x61...0x66: return b - 0x61 + 10 // 'a'...'f'
    default: return nil
    }
}
