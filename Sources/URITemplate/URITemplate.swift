import Foundation

/// One encoded value that will be joined by an operator.
struct Piece {
    let name: String
    let encoded: String
    let isEmpty: Bool
    /// When true, the output for this piece is `name=value`, with the `=`
    /// even when the value is empty, for operators that normally omit the
    /// name. Used for associative-array explode.
    let includeName: Bool
}

/// A parsed URI Template (RFC 6570).
///
/// Create one from a template string; it is parsed immediately and throws
/// `TemplateError` (with a character position) if the template is not valid.
/// Expansion is then done with a name-to-`URITemplate.Value` dictionary.
public struct URITemplate: Hashable, Sendable, CustomStringConvertible {
    public let parsed: ParsedTemplate
    public let template: String

    /// Parses the template. Throws `TemplateError` if it is not valid.
    public init(_ template: String) throws {
        self.parsed = try URITemplateParser.parse(template)
        self.template = template
    }

    /// The template string.
    public var description: String { template }

    /// The names of the variables in the template, each once, in the order
    /// they first appear.
    public var variableNames: [String] {
        var seen = Set<String>()
        return parsed.expressions.flatMap(\.varspecs).map(\.name).filter { seen.insert($0).inserted }
    }

    /// Expands the template with the given values.
    ///
    /// Throws `ExpansionError.prefixOnComposite` when a variable with a
    /// prefix modifier (`{var:3}`) has a list or an associative array as its
    /// value.
    public func expand(with values: [String: URITemplate.Value]) throws -> String {
        var out = ""
        for part in parsed.parts {
            switch part {
            case .literal(let s):
                out += percentEncode(s, keepReserved: true, keepTriplets: true)
            case .expression(let e):
                out += try expandExpression(e, values)
            }
        }
        return out
    }

    // MARK: - Expansion

    func expandExpression(_ e: URITemplate.Expression, _ values: [String: URITemplate.Value]) throws -> String {
        // Determine the encoding mode for this operator.
        let keepReserved: Bool
        let keepTriplets: Bool
        switch e.op {
        case nil, .dot, .slash, .semicolon, .question, .ampersand:
            keepReserved = false
            keepTriplets = false
        case .plus, .hash:
            keepReserved = true
            keepTriplets = true
        }

        // A "piece" is one encoded value that will be joined.
        // For operators that need the name (;, ?, &), we track it.

        var pieces: [Piece] = []

        for vs in e.varspecs {
            let value = values[vs.name] ?? .undefined
            if value.isUndefined { continue }

            // Apply prefix to the raw string before encoding.
            // Prefix only applies to string values.
            if let prefix = vs.prefix {
                guard let s = value.stringValue else {
                    throw ExpansionError.prefixOnComposite(vs.name)
                }
                let truncated = prefixOfCharacters(s, prefix, keepTriplets: keepTriplets)
                let encoded = percentEncode(truncated, keepReserved: keepReserved, keepTriplets: keepTriplets)
                pieces.append(Piece(name: vs.name, encoded: encoded, isEmpty: truncated.isEmpty, includeName: false))
                continue
            }

            switch value {
            case .string(let s):
                let encoded = percentEncode(s, keepReserved: keepReserved, keepTriplets: keepTriplets)
                pieces.append(Piece(name: vs.name, encoded: encoded, isEmpty: s.isEmpty, includeName: false))

            case .list(let items):
                if vs.explode {
                    for item in items {
                        let encoded = percentEncode(item, keepReserved: keepReserved, keepTriplets: keepTriplets)
                        pieces.append(Piece(name: vs.name, encoded: encoded, isEmpty: item.isEmpty, includeName: false))
                    }
                } else {
                    let joined = items.map {
                        percentEncode($0, keepReserved: keepReserved, keepTriplets: keepTriplets)
                    }.joined(separator: ",")
                    pieces.append(Piece(name: vs.name, encoded: joined, isEmpty: false, includeName: false))
                }

            case .assoc(let entries):
                if vs.explode {
                    for entry in entries {
                        let encName = percentEncode(entry.name, keepReserved: keepReserved, keepTriplets: keepTriplets)
                        let encVal = percentEncode(entry.value, keepReserved: keepReserved, keepTriplets: keepTriplets)
                        pieces.append(Piece(name: encName, encoded: encVal, isEmpty: entry.value.isEmpty, includeName: true))
                    }
                } else {
                    // name,value,name,value,... comma-joined
                    let parts: [String] = entries.flatMap { entry in
                        [
                            percentEncode(entry.name, keepReserved: keepReserved, keepTriplets: keepTriplets),
                            percentEncode(entry.value, keepReserved: keepReserved, keepTriplets: keepTriplets)
                        ]
                    }
                    let joined = parts.joined(separator: ",")
                    pieces.append(Piece(name: vs.name, encoded: joined, isEmpty: false, includeName: false))
                }

            case .undefined:
                break
            }
        }

        // Now join the pieces based on the operator.
        return joinPieces(pieces, op: e.op)
    }

    private func joinPieces(_ pieces: [Piece], op: URITemplate.Operator?) -> String {
        guard !pieces.isEmpty else { return "" }

        // Helper: render one piece, optionally including its name.
        func render(_ p: Piece, includeName: Bool) -> String {
            includeName ? "\(p.name)=\(p.encoded)" : p.encoded
        }

        switch op {
        case nil, .plus:
            // Comma-separated.
            return pieces.map { render($0, includeName: $0.includeName) }.joined(separator: ",")

        case .hash:
            // # + comma-separated.
            return "#" + pieces.map { render($0, includeName: $0.includeName) }.joined(separator: ",")

        case .dot:
            // . + dot-separated.
            return "." + pieces.map { render($0, includeName: $0.includeName) }.joined(separator: ".")

        case .slash:
            // / + slash-separated.
            return "/" + pieces.map { render($0, includeName: $0.includeName) }.joined(separator: "/")

        case .semicolon:
            // ;name=value;name=value;...
            // For empty values, drop the = (just ;name).
            var parts: [String] = []
            for p in pieces {
                if p.isEmpty {
                    parts.append(";\(p.name)")
                } else {
                    parts.append(";\(p.name)=\(p.encoded)")
                }
            }
            return parts.joined(separator: "")

        case .question:
            // ?name=value&name=value&...
            // For empty values, keep the = (just ?name= / &name=).
            var parts: [String] = []
            for (i, p) in pieces.enumerated() {
                let prefix = i == 0 ? "?" : "&"
                if p.isEmpty {
                    parts.append("\(prefix)\(p.name)=")
                } else {
                    parts.append("\(prefix)\(p.name)=\(p.encoded)")
                }
            }
            return parts.joined(separator: "")

        case .ampersand:
            // &name=value&name=value&...
            // For empty values, keep the = (just &name=).
            var parts: [String] = []
            for p in pieces {
                if p.isEmpty {
                    parts.append("&\(p.name)=")
                } else {
                    parts.append("&\(p.name)=\(p.encoded)")
                }
            }
            return parts.joined(separator: "")
        }
    }

    /// Matches the URI against the template, returning the variables that
    /// would expand to it. Returns `nil` if the URI does not match.
    ///
    /// When no values would expand to exactly `uri`, loosely encoded URIs
    /// still match: `+`, `:`, `/` and `?` left unencoded in a query value,
    /// needlessly encoded characters such as `%41`, and raw non-ASCII text.
    /// Such bindings may not re-expand to `uri`; use `matchStrict(_:)` when
    /// every binding must round-trip.
    ///
    /// Throws `MatchError.ambiguousTemplate` if the template's expressions
    /// cannot be separated unambiguously (see `docs/MATCHING.md`).
    public func match(_ uri: String) throws -> [String: URITemplate.Value]? {
        if let strict = try matchStrict(uri) { return strict }
        var engine = MatchEngine(template: self, uri: uri, lenient: true)
        return try engine.run()
    }

    /// Like `match(_:)`, but returns only bindings that re-expand to `uri`
    /// (up to the case of percent-encoding hex digits), and `nil` for any
    /// URI that no values could expand to.
    public func matchStrict(_ uri: String) throws -> [String: URITemplate.Value]? {
        var engine = MatchEngine(template: self, uri: uri)
        return try engine.run()
    }
}

/// An expansion error.
public enum ExpansionError: Error, Equatable, Sendable, CustomStringConvertible {
    case prefixOnComposite(String)
    /// Never thrown: an undefined variable is skipped, as RFC 6570 requires,
    /// even with a prefix modifier. Kept so existing `switch` statements keep
    /// compiling.
    case prefixOnUndefined(String)

    public var description: String {
        switch self {
        case .prefixOnComposite(let n): return "prefix modifier on composite value for \"\(n)\""
        case .prefixOnUndefined(let n): return "prefix modifier on undefined value for \"\(n)\""
        }
    }
}

/// A matching error.
public enum MatchError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The template's expressions cannot be separated unambiguously: an
    /// expression is immediately followed by another expression (or the end
    /// of the template) with no literal text between them, and neither the
    /// following expression's operator nor the preceding one provides a
    /// delimiter that cannot appear inside a value. See `docs/MATCHING.md`.
    case ambiguousTemplate(String)

    public var description: String {
        switch self {
        case .ambiguousTemplate(let t):
            return "ambiguous template \"\(t)\": an expression is not separated from what follows by literal text or an unambiguous operator delimiter"
        }
    }
}
