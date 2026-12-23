import Foundation

/// An error building `URITemplate.Value`s from an `Encodable` value.
public enum ValueError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The top-level encoded value was not a JSON object.
    case notAnObject
    /// A value could not be represented as a string, a list of strings, or
    /// an associative array of strings: a list or an object nested inside
    /// another.
    case notRepresentable(String)
    /// The encoded value nests objects or arrays deeper than the parser
    /// accepts (256 levels).
    case nestingTooDeep

    public var description: String {
        switch self {
        case .notAnObject:
            return "the encoded value is not a JSON object"
        case .notRepresentable(let k):
            return "the value for key \"\(k)\" is not a string, a list of strings, or an associative array of strings"
        case .nestingTooDeep:
            return "the encoded value is nested too deeply"
        }
    }
}

// MARK: - Building values

extension URITemplate.Value {
    /// Builds a name-to-`URITemplate.Value` dictionary from an `Encodable` value.
    ///
    /// The value is encoded to JSON and each top-level key becomes a
    /// variable. A string, number, or boolean becomes a string value; an
    /// array of them becomes a list; and an object of them becomes an
    /// associative array. `null` is an undefined value (RFC 6570 section
    /// 2.3): it is left out, at the top level and inside lists and objects.
    /// A list or an object inside another throws `ValueError`.
    ///
    /// `JSONEncoder` doesn't keep the order of an object's keys, so the pairs
    /// of an associative array are sorted by name. Build a `URITemplate.Value.assoc` for
    /// any other order.
    ///
    /// ```swift
    /// struct Query: Encodable { let q: String; let tags: [String] }
    /// let values = try Value.values(from: Query(q: "swift", tags: ["a", "b"]))
    /// // ["q": .string("swift"), "tags": .list(["a", "b"])]
    /// ```
    public static func values<T: Encodable>(from encodable: T) throws -> [String: Self] {
        let data = try JSONEncoder().encode(encodable)
        let text = String(decoding: data, as: UTF8.self)
        var parser = OrderedJSONParser(text)
        let root: JSONValue
        do {
            root = try parser.parse()
        } catch JSONError.tooDeep {
            throw ValueError.nestingTooDeep
        }
        guard let entries = root.objectValue else {
            throw ValueError.notAnObject
        }
        var out: [String: Self] = [:]
        for (key, v) in entries {
            out[key] = try Self.from(json: v, key: key)
        }
        return out
    }

    /// Maps a JSON value to a `URITemplate.Value`, or throws `ValueError`. Returns `nil`
    /// for `null`.
    private static func from(json: JSONValue, key: String) throws -> Self? {
        switch json {
        case .array(let items):
            return .list(try items.compactMap { try scalarText($0, key: key) })
        case .object(let entries):
            let pairs = try entries.compactMap { name, value in
                try scalarText(value, key: key).map { AssocEntry(name: name, value: $0) }
            }
            return .assoc(pairs.sorted { $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) })
        default:
            return try scalarText(json, key: key).map { .string($0) }
        }
    }

    /// The text of a string, a number, or a boolean, and `nil` for `null`.
    private static func scalarText(_ json: JSONValue, key: String) throws -> String? {
        switch json {
        case .string(let s): return s
        case .number(let digits): return numberText(digits)
        case .bool(let b): return String(b)
        case .null: return nil
        case .array, .object: throw ValueError.notRepresentable(key)
        }
    }

    /// The text for a JSON number. Integers and decimals keep every digit
    /// they were written with. A fraction of 17 digits or more is a `Double`
    /// that some systems write in full (`0.10000000000000001`), so it is
    /// shortened to the shortest text that reads back as the same `Double`.
    static func numberText(_ digits: String) -> String {
        guard digits.contains("."), let double = Double(digits) else { return digits }
        let significant = digits.utf8.prefix { $0 != 0x65 && $0 != 0x45 }
            .filter { (0x30...0x39).contains($0) }.drop { $0 == 0x30 }.count
        return significant == 17 ? String(double) : digits
    }
}

// MARK: - Convenience expansion

extension URITemplate {
    /// Expands the template with a plain string dictionary.
    ///
    /// Each value is treated as a string value. This is a convenience for
    /// the common case where every variable is a single string.
    public func expand(with strings: [String: String]) throws -> String {
        try expand(with: strings.mapValues { .string($0) })
    }
}

// MARK: - URL and URLComponents

extension URITemplate {
    /// Expands the template and returns the result as a `URL`.
    ///
    /// The expansion must be an absolute URL (have a scheme); otherwise this
    /// returns `nil`.
    public func expandURL(with values: [String: URITemplate.Value]) throws -> URL? {
        let s = try expand(with: values)
        guard let url = URL(string: s), url.scheme != nil else {
            return nil
        }
        return url
    }

    /// Expands the template and returns the result as a `URLComponents`.
    ///
    /// The template must expand to a valid URL; otherwise this returns
    /// `nil`.
    public func expandComponents(with values: [String: URITemplate.Value]) throws -> URLComponents? {
        let s = try expand(with: values)
        return URLComponents(string: s)
    }
}
