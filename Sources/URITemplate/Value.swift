/// One name/value pair of an associative-array value.
public struct AssocEntry: Hashable, Sendable {
    public let name: String
    public let value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

extension URITemplate {
    /// A variable value for expansion (RFC 6570 section 2.3).
    ///
    /// A value is a string, a list of strings, or an associative array of
    /// strings (pair order kept), or undefined. An empty list or an empty
    /// associative array produces no output during expansion, the same as an
    /// undefined value (RFC 6570 section 2.3); see `isUndefined`.
    public enum Value: Hashable, Sendable {
        case string(String)
        case list([String])
        case assoc([AssocEntry])
        case undefined

        /// True for list and associative-array values.
        public var isComposite: Bool {
            switch self {
            case .string, .undefined: return false
            case .list, .assoc: return true
            }
        }

        /// True when the value is undefined, or is an empty list or empty
        /// associative array — all of which produce no output during expansion
        /// (RFC 6570 section 2.3). An empty string is a defined value and does
        /// not count.
        public var isUndefined: Bool {
            switch self {
            case .undefined: return true
            case .string: return false
            case .list(let a): return a.isEmpty
            case .assoc(let a): return a.isEmpty
            }
        }

        /// The string, if this is a string value.
        public var stringValue: String? {
            if case .string(let s) = self { return s }
            return nil
        }

        /// The list of string values, if this is a list value.
        public var listValue: [String]? {
            if case .list(let a) = self { return a }
            return nil
        }

        /// The associative entries, if this is an associative-array value.
        public var assocValue: [AssocEntry]? {
            if case .assoc(let a) = self { return a }
            return nil
        }
    }
}

// MARK: - Literal conformances

extension URITemplate.Value: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self = .string(value)
    }
}

extension URITemplate.Value: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: String...) {
        self = .list(Array(elements))
    }
}

extension URITemplate.Value: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, String)...) {
        self = .assoc(elements.map { AssocEntry(name: $0.0, value: $0.1) })
    }
}
