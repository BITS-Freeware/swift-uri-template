// Reverse expansion: match a URI against a template and recover the
// variable values that would expand to it.
//
// The engine walks the template parts left to right over the URI's bytes.
// Literals are matched verbatim (after the same percent-encoding expansion
// applies to them). Each expression is a choice point: it may end at any
// position where what follows can start (an occurrence of the next literal,
// the next expression's `.` prefix, or the end of the URI), provided the text
// it consumes uses only characters its expansion could produce. Candidates
// are tried shortest first, with iterative backtracking (no recursion).
//
// When every part is placed, each expression's text is turned back into
// values (MatchBinding.swift) and the whole template is re-expanded; the
// match is accepted only if that reproduces the URI, up to the case of
// percent-encoding hex digits. So every returned binding round-trips.
//
// Cost: lookup tables (MatchTables.swift) make each search step O(1); failed
// (part, position) states are remembered; and all work (steps, table
// building, final checks) is charged to a budget linear in the URI length.
// Running out of budget reports no match.

/// Walks a template against a URI and recovers the variable values.
struct MatchEngine {
    /// Work allowed for one `match` call: `baseBudget + perByteBudget * n`.
    static let baseBudget = 2_000_000
    static let perByteBudget = 16

    let template: URITemplate
    let bytes: [UInt8]
    let parts: [ParsedTemplate.Part]
    /// The percent-encoded text of each literal part (nil for expressions).
    let literals: [[UInt8]?]

    var work = 0
    let budget: Int
    /// Lenient matching (the default `match`, after a strict search finds
    /// nothing): accepts loosely encoded URIs, such as `+`, `:` or `/` in a
    /// query value, needlessly encoded unreserved characters (`%41`) and raw
    /// non-ASCII text, without the re-expansion check.
    let lenient: Bool
    /// Lookup tables, built lazily and shared by key within one call.
    var tables: [[Int]] = []
    var tableIndex: [String: Int] = [:]

    init(template: URITemplate, uri: String, lenient: Bool = false) {
        self.lenient = lenient
        self.template = template
        self.bytes = Array(uri.utf8)
        self.parts = template.parsed.parts
        self.literals = parts.map { part in
            guard case .literal(let s) = part else { return nil }
            return Array(percentEncode(s, keepReserved: true, keepTriplets: true).utf8)
        }
        self.budget = Self.baseBudget + Self.perByteBudget * bytes.count
    }

    struct OutOfBudget: Error {}

    /// Where an expression may end.
    enum ChoiceKind {
        /// The next part is a literal (table of its occurrences).
        case literal(Int)
        /// The next part is a `.` expression: a `.`, the end of the valid
        /// text, or (when the expressions that follow are empty) the next
        /// literal.
        case adjacent(dots: Int, nextLiteral: Int?)
        /// The expression is the last part: it must reach the end.
        case end
    }

    struct Choice {
        let part: Int
        let start: Int
        let limit: Int
        let kind: ChoiceKind
        var searchFrom: Int
        /// Set when a final check failed while this choice was open; its
        /// failure may then depend on earlier parts, so it is not memoized.
        var tainted = false
    }

    /// Runs the match. Returns the recovered values, or `nil` when the URI
    /// does not match the template. Throws `MatchError.ambiguousTemplate`
    /// when the template's expressions cannot be separated.
    mutating func run() throws -> [String: URITemplate.Value]? {
        try checkSeparable()
        // Expansion output is always ASCII.
        if !lenient { guard bytes.allSatisfy({ $0 < 0x80 }) else { return nil } }
        do {
            return try search()
        } catch is OutOfBudget {
            return nil
        }
    }

    /// Adjacent expressions are separable only by a following `.` operator,
    /// whose prefix is unreserved (see docs/MATCHING.md).
    func checkSeparable() throws {
        for i in parts.indices.dropLast() {
            guard case .expression = parts[i], case .expression(let next) = parts[i + 1] else { continue }
            if next.op != .dot { throw MatchError.ambiguousTemplate(template.template) }
        }
    }

    mutating func charge(_ units: Int) throws {
        work += units
        if work > budget { throw OutOfBudget() }
    }

    private mutating func search() throws -> [String: URITemplate.Value]? {
        let n = bytes.count
        var segments = [(start: Int, end: Int)](repeating: (0, 0), count: parts.count)
        var stack: [Choice] = []
        var failed = Set<Int>()
        var i = 0
        var cursor = 0

        search: while true {
            try charge(1)
            if i == parts.count {
                if cursor == n {
                    if let values = try finish(segments) { return values }
                    for k in stack.indices { stack[k].tainted = true }
                }
            } else if let lit = literals[i] {
                try charge(lit.count)
                if matchLiteral(lit, at: cursor) {
                    cursor += lit.count
                    i += 1
                    continue search
                }
            } else if case .expression(let expr) = parts[i], !failed.contains(i * (n + 1) + cursor) {
                stack.append(try makeChoice(part: i, expr: expr, start: cursor))
            }

            // Failure (or a freshly pushed choice): take the next candidate
            // of the newest choice point, discarding exhausted ones.
            while var choice = stack.popLast() {
                if let end = try nextCandidate(&choice) {
                    segments[choice.part] = (choice.start, end)
                    i = choice.part + 1
                    cursor = end
                    stack.append(choice)
                    continue search
                }
                if !choice.tainted { failed.insert(choice.part * (n + 1) + choice.start) }
            }
            return nil
        }
    }

    private mutating func makeChoice(part i: Int, expr: URITemplate.Expression, start: Int) throws -> Choice {
        let limit = try validLimit(expr, from: start)
        let kind: ChoiceKind
        if i + 1 == parts.count {
            kind = .end
        } else if let lit = literals[i + 1] {
            kind = .literal(try occurrenceTable(lit))
        } else {
            // The following `.` expressions may all be empty: the literal
            // after them is then where this expression ends.
            var j = i + 1
            while j < parts.count && literals[j] == nil { j += 1 }
            var nextLiteral: Int?
            if j < parts.count, let lit = literals[j] { nextLiteral = try occurrenceTable(lit) }
            kind = .adjacent(dots: try occurrenceTable([0x2E]), nextLiteral: nextLiteral)
        }
        return Choice(part: i, start: start, limit: limit, kind: kind, searchFrom: start)
    }

    /// The next end position for a choice, in increasing order.
    private mutating func nextCandidate(_ c: inout Choice) throws -> Int? {
        while c.searchFrom <= c.limit {
            try charge(1)
            let p = c.searchFrom
            var q: Int
            switch c.kind {
            case .end:
                q = bytes.count
            case .literal(let t):
                q = tables[t][p]
            case .adjacent(let dots, let nextLiteral):
                q = min(c.limit, tables[dots][p])
                if let t = nextLiteral { q = min(q, tables[t][p]) }
            }
            guard q <= c.limit else { break }
            c.searchFrom = q + 1
            if !cutsTriplet(at: q, start: c.start) { return q }
        }
        c.searchFrom = Int.max
        return nil
    }

    /// Binds every expression and accepts the match only if re-expanding
    /// reproduces the URI.
    private mutating func finish(_ segments: [(start: Int, end: Int)]) throws -> [String: URITemplate.Value]? {
        try charge(4 * bytes.count + parts.count)
        if lenient { return looseFinish(segments) }
        var values: [String: URITemplate.Value] = [:]
        var fromPrefix = Set<String>()
        for (idx, part) in parts.enumerated() {
            guard case .expression(let expr) = part else { continue }
            let seg = segments[idx]
            guard let bound = bindExpression(expr, bytes[seg.start..<seg.end]) else { return nil }
            merge(bound, into: &values, fromPrefix: &fromPrefix)
        }
        guard let out = try? template.expand(with: values),
              normalizedHexCase(out.utf8) == normalizedHexCase(bytes) else { return nil }
        return values
    }

    /// Lenient binding: each expression is read back as strictly as it
    /// round-trips, else loosely; only a variable bound to two different
    /// values rejects the match.
    private func looseFinish(_ segments: [(start: Int, end: Int)]) -> [String: URITemplate.Value]? {
        var values: [String: URITemplate.Value] = [:]
        var fromPrefix = Set<String>()
        for (idx, part) in parts.enumerated() {
            guard case .expression(let expr) = part else { continue }
            let text = bytes[segments[idx].start..<segments[idx].end]
            guard let bound = bindExpression(expr, text) ?? looseBind(expr, text) else { return nil }
            for b in bound where !b.fromPrefix && b.value != .undefined {
                if let old = values[b.name], old != .undefined, !fromPrefix.contains(b.name), old != b.value {
                    return nil
                }
            }
            merge(bound, into: &values, fromPrefix: &fromPrefix)
        }
        return values
    }

    // MARK: - Text helpers

    /// True when the encoded literal occurs at `cursor`.
    func matchLiteral(_ e: [UInt8], at cursor: Int) -> Bool {
        guard cursor + e.count <= bytes.count else { return false }
        for (j, c) in e.enumerated() where bytes[cursor + j] != c {
            return false
        }
        return true
    }

    /// True when a segment ending at `p` would split a `%XX` triplet. Inside
    /// valid text every `%` starts a triplet.
    func cutsTriplet(at p: Int, start: Int) -> Bool {
        (p - 1 >= start && bytes[p - 1] == 0x25) || (p - 2 >= start && bytes[p - 2] == 0x25)
    }
}

/// The bytes of `s` with the two characters after every `%` upper-cased
/// (RFC 3986 section 6.2.2.1: hex digit case is not significant).
func normalizedHexCase<S: Sequence>(_ s: S) -> [UInt8] where S.Element == UInt8 {
    var out: [UInt8] = []
    var pending = 0
    for b in s {
        if pending > 0, (0x61...0x66).contains(b) { out.append(b - 0x20) } else { out.append(b) }
        pending = b == 0x25 ? 2 : max(0, pending - 1)
    }
    return out
}
