// Reverse expansion: match a URI against a template and recover the
// variable values that would expand to it.
//
// The engine walks the template parts left to right, consuming the URI.
// Literals are matched verbatim (after the same percent-encoding expansion
// applies to them). An expression is bounded by what follows: a literal, the
// end of the URI, or, when two expressions are adjacent, the following
// expression's operator prefix, which is usable as a boundary only when it is
// unreserved (see docs/MATCHING.md).
//
// The text an expression consumes must be text that expanding that
// expression could produce (`isValidExpansionText`), so every returned
// binding re-expands to the matched URI. When a literal occurs several times,
// the engine backtracks over the occurrences. Backtracking is iterative (no
// recursion, so long templates cannot overflow the stack), remembers failed
// states so the search is polynomial, and stops after a fixed step budget, in
// which case the URI is reported as not matching.

import Foundation

/// Walks a template against a URI and recovers the variable values.
struct MatchEngine {
    /// The most search steps one `match` call may take before giving up.
    static let stepBudget = 2_000_000

    let template: URITemplate
    let uri: String

    // The URI as a character array; the cursor is an index into it.
    let chars: [Character]

    init(template: URITemplate, uri: String) {
        self.template = template
        self.uri = uri
        self.chars = Array(uri)
    }

    /// A choice point: an expression followed by a literal, which may end at
    /// any valid occurrence of that literal.
    private struct Choice {
        let part: Int
        let start: Int
        var searchFrom: Int
        let limit: Int
        let literal: [Character]
    }

    private struct State: Hashable {
        let part: Int
        let cursor: Int
    }

    /// Runs the match. Returns the recovered values, or `nil` when the URI
    /// does not match the template. Throws `MatchError.ambiguousTemplate`
    /// when the template's expressions cannot be separated.
    func run() throws -> [String: Value]? {
        let parts = template.parsed.parts
        var segments = [(start: Int, end: Int)](repeating: (0, 0), count: parts.count)
        var choices: [Choice] = []
        var failed = Set<State>()
        var steps = 0
        var i = 0
        var cursor = 0

        search: while true {
            steps += 1
            if steps > Self.stepBudget { return nil }

            var ok = true
            if i == parts.count {
                if cursor == chars.count { break search }
                ok = false
            } else {
                switch parts[i] {
                case .literal(let lit):
                    let encoded = Array(percentEncode(lit, keepReserved: true, keepTriplets: true))
                    if matchLiteral(encoded, at: cursor) {
                        cursor += encoded.count
                        i += 1
                    } else {
                        ok = false
                    }

                case .expression(let expr):
                    let state = State(part: i, cursor: cursor)
                    if failed.contains(state) {
                        ok = false
                    } else if i + 1 < parts.count, case .literal(let lit) = parts[i + 1] {
                        let encoded = Array(percentEncode(lit, keepReserved: true, keepTriplets: true))
                        let limit = validLimit(expr, from: cursor)
                        choices.append(Choice(part: i, start: cursor, searchFrom: cursor, limit: limit, literal: encoded))
                        ok = false // resolved by taking the first candidate below
                    } else {
                        let end: Int
                        if i + 1 < parts.count, case .expression(let next) = parts[i + 1] {
                            guard let delim = safeDelimiter(next: next) else {
                                throw MatchError.ambiguousTemplate(template.template)
                            }
                            end = findChar(delim, from: cursor) ?? cursor
                        } else {
                            end = chars.count
                        }
                        if isValidExpansionText(expr, from: cursor, to: end) {
                            segments[i] = (cursor, end)
                            cursor = end
                            i += 1
                        } else {
                            failed.insert(state)
                            ok = false
                        }
                    }
                }
            }
            if ok { continue }

            // Failure (or a freshly pushed choice): take the next candidate of
            // the newest choice point, discarding exhausted ones.
            while var choice = choices.last {
                if let end = nextCandidate(&choice) {
                    choices[choices.count - 1] = choice
                    segments[choice.part] = (choice.start, end)
                    i = choice.part + 1
                    cursor = end
                    continue search
                }
                failed.insert(State(part: choice.part, cursor: choice.start))
                choices.removeLast()
            }
            return nil
        }

        var values: [String: Value] = [:]
        for (idx, part) in parts.enumerated() {
            guard case .expression(let expr) = part else { continue }
            let seg = segments[idx]
            let encoded = String(chars[seg.start..<seg.end])
            try bind(expr, encoded: encoded, isEmpty: encoded.isEmpty, into: &values)
        }
        return values
    }

    // MARK: - Literals

    /// True when the encoded literal occurs at `cursor`.
    private func matchLiteral(_ e: [Character], at cursor: Int) -> Bool {
        guard cursor + e.count <= chars.count else { return false }
        for (j, c) in e.enumerated() where chars[cursor + j] != c {
            return false
        }
        return true
    }

    /// The next end position for a choice: an occurrence of its literal at or
    /// after `searchFrom`, not past the valid limit, not inside a triplet.
    private func nextCandidate(_ c: inout Choice) -> Int? {
        let e = c.literal
        var p = c.searchFrom
        while p <= c.limit, p + e.count <= chars.count {
            if matchLiteral(e, at: p), !cutsTriplet(at: p, start: c.start) {
                c.searchFrom = p + 1
                return p
            }
            p += 1
        }
        c.searchFrom = chars.count + 1
        return nil
    }

    /// True when a segment ending at `p` would split a `%XX` triplet.
    private func cutsTriplet(at p: Int, start: Int) -> Bool {
        if p - 1 >= start, chars[p - 1] == "%" { return true }
        if p - 2 >= start, chars[p - 2] == "%", p < chars.count,
           isHexChar(chars[p - 1]), isHexChar(chars[p]) { return true }
        return false
    }

    // MARK: - Expression text

    /// The characters an expression's expansion may contain, besides
    /// unreserved characters and `%XX` triplets: the operator's own
    /// punctuation, plus reserved characters for `+` and `#`.
    private func extraAllowed(_ op: Operator?) -> (reserved: Bool, extra: String) {
        switch op {
        case nil: return (false, ",=")
        case .plus, .hash: return (true, "")
        case .dot: return (false, ",.=")
        case .slash: return (false, ",/=")
        case .semicolon: return (false, ",;=")
        case .question, .ampersand: return (false, ",&=?")
        }
    }

    /// The first index at or after `from` where the text can no longer be
    /// output of the expression (or the end of the URI).
    private func validLimit(_ expr: Expression, from: Int) -> Int {
        let (reserved, extra) = extraAllowed(expr.op)
        var j = from
        while j < chars.count {
            let c = chars[j]
            guard let b = c.asciiValue else { return j }
            if isUnreserved(b) || (reserved && isReserved(b)) || extra.contains(c) {
                j += 1
            } else if b == 0x25, j + 2 < chars.count,
                      isHexChar(chars[j + 1]), isHexChar(chars[j + 2]) {
                j += 3
            } else {
                return j
            }
        }
        return j
    }

    private func isValidExpansionText(_ expr: Expression, from: Int, to end: Int) -> Bool {
        validLimit(expr, from: from) >= end
    }

    private func isHexChar(_ c: Character) -> Bool {
        guard let b = c.asciiValue else { return false }
        return isHexDigit(b)
    }

    // The next expression's operator prefix character, when it is a safe
    // boundary. Only `.` uses an unreserved prefix character (see
    // docs/MATCHING.md); `+` and the default operator add no prefix.
    private func safeDelimiter(next: Expression) -> Character? {
        guard let op = next.op else { return nil }
        let c = op.rawValue
        return isUnreserved(c.asciiValue ?? 0) ? c : nil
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
}
