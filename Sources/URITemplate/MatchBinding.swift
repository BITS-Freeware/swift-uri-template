// Binding: turns the text an expression matched back into variable values.
//
// The text is split the way expansion joins it and decoded. The result is
// then re-expanded and compared with the text (up to hex digit case), so a
// binding is returned only when it reproduces exactly what was matched.

/// One way of reading an expression's text.
struct Reading {
    let mode: DecodeMode
    let alt: Bool
    /// True for `+` and `#`, which copy the triplets in a value.
    var keepsTriplets = false
}

/// One variable recovered from an expression's text.
struct BoundVar {
    let name: String
    let value: URITemplate.Value
    /// True when the varspec had a prefix modifier (the value may be cut).
    let fromPrefix: Bool
}

extension MatchEngine {
    /// The variables `expr` binds when it expanded to `text`, or `nil` when
    /// no reading of the text re-expands to it.
    func bindExpression(_ expr: URITemplate.Expression, _ text: ArraySlice<UInt8>) -> [BoundVar]? {
        if text.isEmpty {
            return expr.varspecs.map { BoundVar(name: $0.name, value: .undefined, fromPrefix: $0.prefix != nil) }
        }
        let target = normalizedHexCase(text)
        // `+` and `#` keep triplets, so when the fully decoded value does not
        // re-expand to the text, keep the triplets it would not reproduce.
        let keepsTriplets = expr.op == .plus || expr.op == .hash
        let modes: [DecodeMode] = keepsTriplets ? [.full, .keepReproducible] : [.full]
        // `alt` tries the second reading where one text has two: a plain
        // list instead of an exploded assoc (`{+a*}` on `x=`), or a
        // one-item list instead of a string (`{;a}` on `;a=`).
        for mode in modes {
            for alt in [false, true] {
                guard let bound = interpret(expr, text, Reading(mode: mode, alt: alt, keepsTriplets: keepsTriplets)) else { continue }
                var values: [String: URITemplate.Value] = [:]
                var fromPrefix = Set<String>()
                merge(bound, into: &values, fromPrefix: &fromPrefix)
                guard let out = try? template.expandExpression(expr, values) else { continue }
                if normalizedHexCase(out.utf8) == target { return bound }
            }
        }
        return nil
    }

    /// A loose reading of `text` with no re-expansion check, for lenient
    /// matching: triplets are decoded and other characters kept as they are.
    func looseBind(_ expr: URITemplate.Expression, _ text: ArraySlice<UInt8>) -> [BoundVar]? {
        let keepsTriplets = expr.op == .plus || expr.op == .hash
        for alt in [false, true] {
            if let bound = interpret(expr, text, Reading(mode: .full, alt: alt, keepsTriplets: keepsTriplets)) { return bound }
        }
        return nil
    }

    /// Adds bound variables to `values`. A variable bound twice keeps a full
    /// value over a prefix-cut one; re-expansion rejects any real conflict.
    func merge(_ bound: [BoundVar], into values: inout [String: URITemplate.Value], fromPrefix: inout Set<String>) {
        for b in bound {
            let existing = values[b.name]
            if existing == nil || existing == .undefined
                || (fromPrefix.contains(b.name) && !b.fromPrefix && b.value != .undefined) {
                values[b.name] = b.value
                if b.fromPrefix { fromPrefix.insert(b.name) } else { fromPrefix.remove(b.name) }
            }
        }
    }

    private func interpret(_ expr: URITemplate.Expression, _ text: ArraySlice<UInt8>, _ r: Reading) -> [BoundVar]? {
        var body = text
        if let first = expr.op?.rawValue.asciiValue, expr.op != .plus {
            guard body.first == first else { return nil }
            body = body.dropFirst()
        }
        let sep: UInt8
        switch expr.op {
        case nil, .plus, .hash: sep = 0x2C       // ,
        case .dot: sep = 0x2E                    // .
        case .slash: sep = 0x2F                  // /
        case .semicolon: sep = 0x3B              // ;
        case .question, .ampersand: sep = 0x26   // &
        }
        let vss = expr.varspecs
        // A single non-exploded value is never split on the separator: `.`
        // is unreserved, so `{.a}` may legitimately contain it.
        let pieces = (vss.count == 1 && !vss[0].explode) ? [body] : split(body, on: sep)
        let named = expr.op == .semicolon || expr.op == .question || expr.op == .ampersand
        return named ? assignNamed(pieces, vss, r) : assignPositional(pieces, vss, sep, r)
    }

    // MARK: - Positional operators (default, +, #, ., /)

    private func assignPositional(_ pieces: [ArraySlice<UInt8>], _ vss: [VarSpec], _ sep: UInt8,
                                  _ r: Reading) -> [BoundVar]? {
        var out: [BoundVar] = []
        var k = 0
        for (idx, vs) in vss.enumerated() {
            guard k < pieces.count else {
                out.append(BoundVar(name: vs.name, value: .undefined, fromPrefix: vs.prefix != nil))
                continue
            }
            let mine: [ArraySlice<UInt8>]
            if idx == vss.count - 1 && pieces.count - k > 1 {
                // The last varspec takes whatever is left.
                mine = vs.explode ? Array(pieces[k...]) : [join(pieces[k...], sep)]
                k = pieces.count
            } else {
                mine = [pieces[k]]
                k += 1
            }
            guard let v = positionalValue(vs, mine, r) else { return nil }
            out.append(BoundVar(name: vs.name, value: v, fromPrefix: vs.prefix != nil))
        }
        return out
    }

    private func positionalValue(_ vs: VarSpec, _ pieces: [ArraySlice<UInt8>], _ r: Reading) -> URITemplate.Value? {
        if let prefix = vs.prefix {
            guard pieces.count == 1, let s = decode(pieces[0], r.mode),
                  countOfCharacters(s, keepTriplets: r.keepsTriplets) <= prefix else { return nil }
            return .string(s)
        }
        if !vs.explode { return composite(pieces[0], r) }
        if !r.alt && pieces.contains(where: { $0.contains(0x3D) }) {
            return assoc(pieces, r, emptyNeedsEquals: false)
        }
        guard let items = decodeAll(pieces, r) else { return nil }
        return items.count == 1 ? .string(items[0]) : .list(items)
    }

    /// A non-exploded value: one item is a string, an even count above two
    /// reads as an associative array, anything else as a list.
    private func composite(_ text: ArraySlice<UInt8>, _ r: Reading) -> URITemplate.Value? {
        guard let items = decodeAll(split(text, on: 0x2C), r) else { return nil }
        if items.count == 1 { return r.alt ? .list(items) : .string(items[0]) }
        if items.count > 2 && items.count.isMultiple(of: 2) {
            return .assoc(stride(from: 0, to: items.count, by: 2).map {
                AssocEntry(name: items[$0], value: items[$0 + 1])
            })
        }
        return .list(items)
    }

    /// Exploded associative-array pieces: `name=value`, or a bare name for
    /// an empty value after `;`.
    private func assoc(_ pieces: [ArraySlice<UInt8>], _ r: Reading, emptyNeedsEquals: Bool) -> URITemplate.Value? {
        var entries: [AssocEntry] = []
        for piece in pieces {
            let (name, value) = splitName(piece)
            guard let n = decode(name, r.mode) else { return nil }
            guard let value = value else {
                if emptyNeedsEquals { return nil }
                entries.append(AssocEntry(name: n, value: ""))
                continue
            }
            guard let v = decode(value, r.mode) else { return nil }
            entries.append(AssocEntry(name: n, value: v))
        }
        return .assoc(entries)
    }

    // MARK: - Named operators (;, ?, &)

    private func assignNamed(_ pieces: [ArraySlice<UInt8>], _ vss: [VarSpec], _ r: Reading) -> [BoundVar]? {
        let names = pieces.map { splitName($0).name }
        var out: [BoundVar] = []
        var k = 0
        for (idx, vs) in vss.enumerated() {
            let own = Array(vs.name.utf8)
            var mine: [ArraySlice<UInt8>] = []
            if vs.explode {
                while k < pieces.count && names[k].elementsEqual(own) { mine.append(pieces[k]); k += 1 }
                if mine.isEmpty {
                    // An exploded associative array: the pieces up to the
                    // next one named after a later varspec.
                    let later = vss[(idx + 1)...].map { Array($0.name.utf8) }
                    while k < pieces.count && !later.contains(where: { names[k].elementsEqual($0) }) {
                        mine.append(pieces[k])
                        k += 1
                    }
                    if !mine.isEmpty {
                        guard let v = assoc(mine, r, emptyNeedsEquals: false) else { return nil }
                        out.append(BoundVar(name: vs.name, value: v, fromPrefix: false))
                        continue
                    }
                }
            } else if k < pieces.count && names[k].elementsEqual(own) {
                mine = [pieces[k]]
                k += 1
            }
            guard !mine.isEmpty else {
                out.append(BoundVar(name: vs.name, value: .undefined, fromPrefix: vs.prefix != nil))
                continue
            }
            // `;name` (no `=`) is the empty-value form.
            let raw = mine.map { splitName($0).value ?? $0[$0.endIndex...] }
            let value: URITemplate.Value
            if vs.explode {
                guard let items = decodeAll(raw, r) else { return nil }
                value = items.count == 1 ? .string(items[0]) : .list(items)
            } else if let prefix = vs.prefix {
                guard let s = decode(raw[0], r.mode),
                      countOfCharacters(s, keepTriplets: r.keepsTriplets) <= prefix else { return nil }
                value = .string(s)
            } else {
                guard let v = composite(raw[0], r) else { return nil }
                value = v
            }
            out.append(BoundVar(name: vs.name, value: value, fromPrefix: vs.prefix != nil))
        }
        return k == pieces.count ? out : nil
    }

    // MARK: - Splitting and decoding

    /// Splits on `sep`, keeping empty pieces.
    func split(_ s: ArraySlice<UInt8>, on sep: UInt8) -> [ArraySlice<UInt8>] {
        s.split(separator: sep, omittingEmptySubsequences: false)
    }

    func join(_ pieces: ArraySlice<ArraySlice<UInt8>>, _ sep: UInt8) -> ArraySlice<UInt8> {
        ArraySlice(Array(pieces.joined(separator: [sep])))
    }

    /// `name=value` split at the first `=`; `value` is nil without one.
    func splitName(_ piece: ArraySlice<UInt8>) -> (name: ArraySlice<UInt8>, value: ArraySlice<UInt8>?) {
        guard let eq = piece.firstIndex(of: 0x3D) else { return (piece, nil) }
        return (piece[piece.startIndex..<eq], piece[(eq + 1)...])
    }

    func decodeAll(_ pieces: [ArraySlice<UInt8>], _ r: Reading) -> [String]? {
        var out: [String] = []
        for p in pieces {
            guard let s = decode(p, r.mode) else { return nil }
            out.append(s)
        }
        return out
    }
}
