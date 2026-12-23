// Lookup tables for the matcher. Each table has one entry per URI position
// (plus one for the end), is built once per `match` call in linear time, and
// its cost is charged to the call's work budget.

extension MatchEngine {
    /// A table whose entry at `p` is the first position `q >= p` where `lit`
    /// occurs in the URI, or `bytes.count + 1` when there is none.
    mutating func occurrenceTable(_ lit: [UInt8]) throws -> Int {
        let key = "L" + String(decoding: lit, as: UTF8.self)
        if let t = tableIndex[key] { return t }
        let n = bytes.count
        try charge(2 * n + lit.count + 1)
        var next = [Int](repeating: n + 1, count: n + 2)
        if !lit.isEmpty && lit.count <= n {
            // Knuth-Morris-Pratt: mark every occurrence start.
            var fail = [Int](repeating: 0, count: lit.count)
            var k = 0
            for j in 1..<max(1, lit.count) {
                while k > 0 && lit[j] != lit[k] { k = fail[k - 1] }
                if lit[j] == lit[k] { k += 1 }
                fail[j] = k
            }
            k = 0
            for j in 0..<n {
                while k > 0 && bytes[j] != lit[k] { k = fail[k - 1] }
                if bytes[j] == lit[k] { k += 1 }
                if k == lit.count {
                    next[j + 1 - k] = j + 1 - k
                    k = fail[k - 1]
                }
            }
        }
        var p = n
        while p >= 0 {
            if next[p] != p { next[p] = next[p + 1] }
            p -= 1
        }
        tables.append(next)
        tableIndex[key] = tables.count - 1
        return tables.count - 1
    }

    /// The first position at or after `from` where the URI can no longer be
    /// output of `expr` (or the end of the URI). Valid output is unreserved
    /// characters, `%XX` triplets, reserved characters for `+` and `#`, and
    /// the operator's own punctuation.
    mutating func validLimit(_ expr: URITemplate.Expression, from: Int) throws -> Int {
        let (reserved, extra) = allowedCharacters(expr)
        let key = "V" + (reserved ? "r" : "-") + String(decoding: extra, as: UTF8.self)
        let t: Int
        if let found = tableIndex[key] {
            t = found
        } else {
            let n = bytes.count
            try charge(n + 1)
            var limit = [Int](repeating: n, count: n + 1)
            var j = n - 1
            while j >= 0 {
                let b = bytes[j]
                if isUnreserved(b) || (reserved && isReserved(b)) || extra.contains(b) || (lenient && b >= 0x80) {
                    limit[j] = limit[j + 1]
                } else if b == 0x25, j + 2 < n, isHexDigit(bytes[j + 1]), isHexDigit(bytes[j + 2]) {
                    limit[j] = limit[j + 3]
                } else {
                    limit[j] = j
                }
                j -= 1
            }
            tables.append(limit)
            tableIndex[key] = tables.count - 1
            t = tables.count - 1
        }
        return tables[t][from]
    }

    /// Characters an expression's expansion may contain besides unreserved
    /// characters and triplets.
    private func allowedCharacters(_ expr: URITemplate.Expression) -> (reserved: Bool, extra: [UInt8]) {
        let exploded = expr.varspecs.contains { $0.explode }
        let eq: String = exploded ? "=" : ""
        if lenient {
            // Characters loose URIs leave unencoded. Query values may also
            // hold URLs; `/`, `?` and `#` stay separators elsewhere.
            let loose = "!$'()*+:@"
            switch expr.op {
            case .plus, .hash: return (true, [])
            case nil, .dot: return (false, Array(("," + eq + loose).utf8))
            case .slash: return (false, Array((",/" + eq + loose).utf8))
            case .semicolon: return (false, Array((",;=" + loose).utf8))
            case .question: return (false, Array((",&=?/" + loose).utf8))
            case .ampersand: return (false, Array((",&=?/" + loose).utf8))
            }
        }
        switch expr.op {
        case .plus, .hash: return (true, [])
        case nil: return (false, Array(("," + eq).utf8))
        case .dot: return (false, Array(("," + eq).utf8))
        case .slash: return (false, Array((",/" + eq).utf8))
        case .semicolon: return (false, Array(",;=".utf8))
        case .question: return (false, Array(",&=?".utf8))
        case .ampersand: return (false, Array(",&=".utf8))
        }
    }
}
