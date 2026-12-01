import Foundation

/// One variable value in a conformance suite: a string, a list of strings,
/// or an associative array of strings (pair order kept).
public enum Variable: Equatable {
    case string(String)
    case list([String])
    case assoc([String: String])

    public var stringValue: String? {
        switch self {
        case .string(let s): return s
        case .list, .assoc: return nil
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
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HarnessError.badSuite(name)
        }
        var cases: [ConformanceCase] = []
        for (sectionName, sectionValue) in root {
            guard let section = sectionValue as? [String: Any],
                  let testcases = section["testcases"] as? [[Any]] else {
                continue
            }
            let variables = (section["variables"] as? [String: Any]) ?? [:]
            let parsedVars = parseVariables(variables)
            let level = (section["level"] as? Int)
            for tc in testcases {
                guard tc.count >= 2, let template = tc[0] as? String else {
                    throw HarnessError.badCase(sectionName)
                }
                // Negative cases use `false` as the expected result: the
                // template must fail to parse or expand.
                if tc[1] is NSNull || (tc[1] as? Bool) == false {
                    cases.append(ConformanceCase(template: template, expected: [], variables: parsedVars, negative: true, level: level))
                    continue
                }
                guard let expected = parseExpected(tc[1]) else {
                    throw HarnessError.badCase(sectionName)
                }
                cases.append(ConformanceCase(template: template, expected: expected, variables: parsedVars, negative: false, level: level))
            }
        }
        return cases
    }

    static func parseExpected(_ raw: Any) -> [String]? {
        if let s = raw as? String { return [s] }
        if let a = raw as? [String] { return a }
        return nil
    }

    static func parseVariables(_ raw: [String: Any]) -> [String: Variable] {
        var out: [String: Variable] = [:]
        for (k, v) in raw {
            if let s = v as? String {
                out[k] = .string(s)
            } else if let a = v as? [String] {
                out[k] = .list(a)
            } else if let o = v as? [String: String] {
                out[k] = .assoc(o)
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
