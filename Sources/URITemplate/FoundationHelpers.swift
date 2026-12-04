import Foundation

/// An error building `Value`s from an `Encodable` value.
public enum ValueError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The top-level encoded value was not a JSON object.
    case notAnObject
    /// A value could not be represented as a string, a list of strings, or
    /// an associative array of strings (for example a nested composite, a
    /// number inside a list, or `null`).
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

extension Value {
    /// Builds a name-to-`Value` dictionary from an `Encodable` value.
    ///
    /// The value is encoded to JSON and each top-level key becomes a
    /// variable. A JSON string, number, or boolean becomes a string value;
    /// an array of strings becomes a list; an object of strings becomes an
    /// associative array (pair order kept). Anything else throws
    /// `ValueError`.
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

    /// Maps a JSON value to a `Value`, or throws `ValueError`.
    private static func from(json: JSONValue, key: String) throws -> Self {
        switch json {
        case .string(let s):
            return .string(s)
        case .number(let n):
            return .string(formatNumber(n))
        case .bool(let b):
            return .string(String(b))
        case .array(let items):
            var out: [String] = []
            for it in items {
                guard case .string(let s) = it else {
                    throw ValueError.notRepresentable(key)
                }
                out.append(s)
            }
            return .list(out)
        case .object(let entries):
            var out: [AssocEntry] = []
            for (k, v) in entries {
                guard case .string(let s) = v else {
                    throw ValueError.notRepresentable(key)
                }
                out.append(AssocEntry(name: k, value: s))
            }
            return .assoc(out)
        case .null:
            throw ValueError.notRepresentable(key)
        }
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
    public func expandURL(with values: [String: Value]) throws -> URL? {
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
    public func expandComponents(with values: [String: Value]) throws -> URLComponents? {
        let s = try expand(with: values)
        return URLComponents(string: s)
    }
}

/// Formats a JSON number as a string: whole numbers without a trailing
/// `.0`, fractional numbers as-is.
private func formatNumber(_ n: Double) -> String {
    if n == n.rounded() && abs(n) < 1e15 {
        return String(Int64(n))
    }
    return String(n)
}
