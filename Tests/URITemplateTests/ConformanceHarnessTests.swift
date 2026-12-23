import XCTest
@testable import URITemplate

/// M1 harness: the vendored suites load with the expected case counts, every
/// positive template parses, and every negative template fails to parse or
/// expand. Real expansion (levels 1-4) arrives in M3/M4; from then on this
/// file asserts the expansion results too.
final class ConformanceHarnessTests: XCTestCase {

    func testSuitesLoadWithExpectedCaseCounts() throws {
        var total = 0
        for suite in SuiteLoader.suites {
            let cases = try SuiteLoader.load(suite.name)
            XCTAssertEqual(cases.count, suite.caseCount,
                           "\(suite.name) must have \(suite.caseCount) cases")
            total += cases.count
        }
        XCTAssertEqual(total, 270, "all four suites together")
    }

    /// Every positive template must parse.
    func testAllPositiveTemplatesParse() throws {
        var failures: [String] = []
        for suite in SuiteLoader.suites where suite.name != "negative-tests.json" {
            let cases = try SuiteLoader.load(suite.name)
            for (i, c) in cases.enumerated() {
                do {
                    _ = try URITemplate(c.template)
                } catch {
                    failures.append("\(suite.name)#\(i): \(c.template): \(error)")
                }
            }
        }
        if !failures.isEmpty {
            XCTFail("\(failures.count) positive templates failed to parse:\n" +
                    failures.prefix(10).joined(separator: "\n"))
        }
    }

    /// Every negative template must fail to parse or expand.
    func testAllNegativeTemplatesFail() throws {
        let cases = try SuiteLoader.load("negative-tests.json")
        var failures: [String] = []
        for (i, c) in cases.enumerated() {
            do {
                let t = try URITemplate(c.template)
                let values = c.variables.mapValues { URITemplate.Value.from($0) }
                _ = try t.expand(with: values)
                failures.append("#\(i): \(c.template) parsed and expanded (should fail)")
            } catch {
                // Expected: parse or expansion failed.
            }
        }
        if !failures.isEmpty {
            XCTFail("\(failures.count) negative templates did not fail:\n" +
                    failures.prefix(10).joined(separator: "\n"))
        }
    }
}

extension URITemplate.Value {
    /// Converts a harness suite variable into a `URITemplate.Value`.
    ///
    /// Returns `Self` (not `URITemplate.Value`): once `URITemplate.Value` conforms to
    /// `ExpressibleByDictionaryLiteral`, the name `URITemplate.Value.Value` inside this
    /// extension resolves to that protocol's associated type (`String`),
    /// shadowing the enum. `Self` avoids the collision.
    static func from(_ v: Variable) -> Self {
        switch v {
        case .string(let s): return .string(s)
        case .list(let a): return .list(a)
        case .assoc(let o): return .assoc(o.map { AssocEntry(name: $0.0, value: $0.1) })
        }
    }
}
