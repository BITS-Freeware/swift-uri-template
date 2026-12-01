import Foundation

/// A URI Template (RFC 6570). Parse and expand; matching arrives in M6.
public struct URITemplate {
    public let template: String
    private let parsed: ParsedTemplate

    /// Creates a template, parsing it immediately.
    ///
    /// Throws `TemplateError` (with a character position) if the template
    /// does not match the RFC 6570 section 2 grammar.
    public init(_ template: String) throws {
        self.template = template
        self.parsed = try URITemplateParser.parse(template)
    }

    /// The parsed form (literals and expressions).
    public var parse: ParsedTemplate { parsed }

    /// Expands the template with the given values.
    ///
    /// M1: real expansion arrives in M3 (levels 1-2) and M4 (levels 3-4).
    /// For now this enforces the one expansion rule the negative suite needs
    /// at M1 — a prefix modifier on a composite value is an error (RFC 6570
    /// section 2.4.1: "Prefix modifiers are not applicable to variables that
    /// have composite values") — and otherwise returns the unexpanded
    /// template.
    public func expand(with values: [String: Value]) throws -> String {
        for expr in parsed.expressions {
            for vs in expr.varspecs {
                if vs.prefix != nil, let v = values[vs.name], v.isComposite {
                    throw ExpansionError.prefixOnComposite(varname: vs.name)
                }
            }
        }
        return template
    }
}

/// An expansion-time error.
public struct ExpansionError: Error, Equatable, CustomStringConvertible {
    public enum Kind: Equatable {
        case prefixOnComposite(varname: String)
    }
    public let kind: Kind
    public var description: String {
        switch kind {
        case .prefixOnComposite(let name):
            return "prefix modifier is not applicable to composite value '\(name)'"
        }
    }

    public static func prefixOnComposite(varname: String) -> ExpansionError {
        ExpansionError(kind: .prefixOnComposite(varname: varname))
    }
}
