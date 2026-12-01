import XCTest
@testable import URITemplate

/// M0 harness: the vendored suites load, have the expected case counts,
/// and every case is run and listed (not skipped silently).
///
/// Expansion is a placeholder until M3, so the failing cases are listed in
/// the test output. Each milestone tightens this test to assert that its
/// suite's cases pass (M3: levels 1-2, M4: spec examples, M5: extended and
/// negative).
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

    /// Runs every case and lists the ones whose expansion does not match
    /// any acceptable result. Until M3+ the placeholder expansion fails
    /// them all; the listing keeps that visible.
    func testAllCasesAreRunAndListed() throws {
        var failures: [String] = []
        for suite in SuiteLoader.suites {
            let cases = try SuiteLoader.load(suite.name)
            for (i, c) in cases.enumerated() {
                let flat = c.variables.reduce(into: [String: String]()) { acc, kv in
                    if let s = kv.value.stringValue { acc[kv.key] = s }
                }
                // Negative cases must fail to parse or expand; the
                // placeholder does neither, so they are listed too.
                let ok: Bool
                if c.negative {
                    ok = false
                } else {
                    let result = URITemplate(c.template).expand(flat)
                    ok = c.expected.contains(result)
                }
                if !ok {
                    let tag = c.negative ? "(negative)" : ""
                    failures.append("\(suite.name)#\(i): \(c.template) \(tag)")
                }
            }
        }
        print("Conformance: \(failures.count) of 270 cases not passing yet (placeholder expansion).")
        for line in failures.prefix(10) { print("  \(line)") }
        if failures.count > 10 { print("  ... and \(failures.count - 10) more") }
    }
}
