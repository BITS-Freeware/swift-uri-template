import Foundation
import URITemplate

/// One variable value in a conformance suite: a string, a list of strings,
/// or an associative array of strings (pair order kept).
public enum Variable {
    case string(String)
    case list([String])
    /// An associative array of strings; pairs in file order (the suite's
    /// expected results depend on that order).
    case assoc([(String, String)])

    public var stringValue: String? {
        switch self {
        case .string(let s): return s
        case .list, .assoc: return nil
        }
    }
}

extension Variable: Equatable {
    public static func == (lhs: Variable, rhs: Variable) -> Bool {
        switch (lhs, rhs) {
        case (.string(let a), .string(let b)): return a == b
        case (.list(let a), .list(let b)): return a == b
        case (.assoc(let a), .assoc(let b)):
            guard a.count == b.count else { return false }
            for i in 0..<a.count where a[i] != b[i] { return false }
            return true
        default: return false
        }
    }
}

/// One conformance case: a template, the acceptable results (a case may
/// list several, since associative arrays have no fixed order), and the
/// variables it expands with. Negative cases (`expected` is `false` in the
/// suite) must fail to parse or expand.
public struct ConformanceCase: Equatable {
    public let template: String
    public let expected: [String]
    public let variables: [String: Variable]
    public let negative: Bool
    /// The RFC 6570 level (1-4) the case belongs to, if the suite section
    /// declares one. `nil` when the section has no `level` field.
    public let level: Int?
}

/// Loads the vendored uritemplate-test suite files.
public enum SuiteLoader {
    /// The four suite files and their case counts (checked by the harness).
    public static let suites: [(name: String, caseCount: Int)] = [
        ("spec-examples.json", 64),
        ("spec-examples-by-section.json", 117),
        ("extended-tests.json", 53),
        ("negative-tests.json", 36),
    ]

    public static func load(_ name: String) throws -> [ConformanceCase] {
        guard let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "uritemplate-test")
            ?? Bundle.module.url(forResource: name, withExtension: nil) else {
            throw HarnessError.suiteNotFound(name)
        }
        let text = try String(contentsOf: url, encoding: .utf8)
        // Parse with the ordered parser: JSONSerialization loses object key
        // order, and the suite's expected results for associative-array
        // variables depend on the key order in the file.
        var parser = OrderedJSONParser(text)
        let root = try parser.parse()
        guard let sections = root.objectValue else {
            throw HarnessError.badSuite(name)
        }
        var cases: [ConformanceCase] = []
        for (sectionName, sectionValue) in sections {
            guard let section = sectionValue.objectValue else { continue }
            func field(_ f: String) -> JSONValue? {
                section.first(where: { $0.0 == f })?.1
            }
            guard let testcases = field("testcases")?.arrayValue else { continue }
            let variables = field("variables")?.objectValue ?? []
            let parsedVars = parseVariables(variables)
            let level = field("level")?.numberValue.map { Int($0) }
            for tc in testcases {
                guard let tcArr = tc.arrayValue, tcArr.count >= 2,
                      let template = tcArr[0].stringValue else {
                    throw HarnessError.badCase(sectionName)
                }
                // Negative cases use `false` as the expected result: the
                // template must fail to parse or expand.
                if case .bool(false) = tcArr[1] {
                    cases.append(ConformanceCase(template: template, expected: [], variables: parsedVars, negative: true, level: level))
                    continue
                }
                guard let expected = parseExpected(tcArr[1]) else {
                    throw HarnessError.badCase(sectionName)
                }
                cases.append(ConformanceCase(template: template, expected: expected, variables: parsedVars, negative: false, level: level))
            }
        }
        return cases
    }

    static func parseExpected(_ raw: JSONValue) -> [String]? {
        if let s = raw.stringValue { return [s] }
        if let a = raw.arrayValue {
            let strings = a.compactMap { $0.stringValue }
            guard strings.count == a.count else { return nil }
            return strings
        }
        return nil
    }

    static func parseVariables(_ raw: [(String, JSONValue)]) -> [String: Variable] {
        var out: [String: Variable] = [:]
        for (k, v) in raw {
            if let s = v.stringValue {
                out[k] = .string(s)
            } else if let a = v.arrayValue {
                let strings = a.compactMap { $0.stringValue }
                if strings.count == a.count {
                    out[k] = .list(strings)
                }
            } else if let o = v.objectValue {
                let pairs = o.compactMap { key, val -> (String, String)? in
                    val.stringValue.map { (key, $0) }
                }
                out[k] = .assoc(pairs)
            } else if let n = v.numberValue {
                // Use a representation that matches the suite's expected
                // output: no trailing zeros, no scientific notation for
                // these magnitudes.
                if n == n.rounded() && abs(n) < 1e15 {
                    out[k] = .string(String(Int(n)))
                } else {
                    out[k] = .string(String(n))
                }
            }
        }
        return out
    }
}

public enum HarnessError: Error, CustomStringConvertible {
    case suiteNotFound(String)
    case badSuite(String)
    case badCase(String)

    public var description: String {
        switch self {
        case .suiteNotFound(let n): return "suite file not found: \(n)"
        case .badSuite(let n): return "suite file has unexpected shape: \(n)"
        case .badCase(let s): return "test case has unexpected shape in section \(s)"
        }
    }
}
