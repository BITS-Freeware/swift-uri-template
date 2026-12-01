import Foundation

/// A parsed URI Template (RFC 6570).
///
/// Create one from a template string; it is parsed immediately and throws
/// `TemplateError` (with a character position) if the template is not valid.
/// Expansion is then done with a name-to-`Value` dictionary.
public struct URITemplate {
    public let parsed: ParsedTemplate
    public let template: String

    /// Parses the template. Throws `TemplateError` if it is not valid.
    public init(_ template: String) throws {
        self.parsed = try URITemplateParser.parse(template)
        self.template = template
    }

    /// Expands the template with the given values.
    ///
    /// M3: levels 1 and 2 (simple string, reserved `+`, fragment `#`).
    /// Level 3+ features (multiple values, named operators, prefix, explode)
    /// throw `ExpansionError`.
    public func expand(with values: [String: Value]) throws -> String {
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

    private func expandExpression(_ e: Expression, _ values: [String: Value]) throws -> String {
        // M3: levels 1 and 2 only. Only the no-operator, `+`, and `#`
        // operators are supported; the named operators are level 3.
        switch e.op {
        case nil, .plus, .hash:
            break
        case .dot, .slash, .semicolon, .question, .ampersand:
            throw ExpansionError.unsupportedOperator
        }
        // Levels 1-2: a single value, no prefix, no explode.
        guard e.varspecs.count == 1 else {
            throw ExpansionError.multipleValues
        }
        let varspec = e.varspecs[0]
        guard varspec.prefix == nil, !varspec.explode else {
            throw ExpansionError.unsupportedModifier
        }
        let value = values[varspec.name] ?? .undefined
        if value.isUndefined {
            return ""
        }
        guard let s = value.stringValue else {
            throw ExpansionError.compositeValue
        }
        switch e.op {
        case nil:
            return percentEncode(s, keepReserved: false, keepTriplets: false)
        case .plus:
            return percentEncode(s, keepReserved: true, keepTriplets: true)
        case .hash:
            return "#" + percentEncode(s, keepReserved: true, keepTriplets: true)
        default:
            throw ExpansionError.unsupportedOperator
        }
    }
}

/// An expansion error.
public enum ExpansionError: Error, Equatable, CustomStringConvertible {
    case prefixOnComposite(String)
    case prefixOnUndefined(String)
    case unsupportedOperator
    case multipleValues
    case unsupportedModifier
    case compositeValue

    public var description: String {
        switch self {
        case .prefixOnComposite(let n): return "prefix modifier on composite value for \"\(n)\""
        case .prefixOnUndefined(let n): return "prefix modifier on undefined value for \"\(n)\""
        case .unsupportedOperator: return "operator not supported at levels 1-2"
        case .multipleValues: return "multiple values not supported at levels 1-2"
        case .unsupportedModifier: return "prefix or explode modifier not supported at levels 1-2"
        case .compositeValue: return "composite value not supported at levels 1-2"
        }
    }
}
