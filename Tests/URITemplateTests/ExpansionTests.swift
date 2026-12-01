import XCTest
@testable import URITemplate

/// M3: levels 1 and 2 expansion against the vendored uritemplate-test suite.
///
/// Runs every case in the spec-examples.json and extended-tests.json suites
/// whose section declares `level` 1 or 2, and checks that the expansion
/// matches the expected result.
final class ExpansionTests: XCTestCase {

    func testLevel12Expansion() throws {
        var failures: [String] = []
        var count = 0
        for suite in SuiteLoader.suites where suite.name != "negative-tests.json" {
            let cases = try SuiteLoader.load(suite.name)
            for (i, c) in cases.enumerated() where c.level == 1 || c.level == 2 {
                count += 1
                do {
                    let t = try URITemplate(c.template)
                    let values = c.variables.mapValues { Value.from($0) }
                    let result = try t.expand(with: values)
                    if result != c.expected[0] {
                        failures.append("\(suite.name)#\(i): \(c.template): got \(result), want \(c.expected[0])")
                    }
                } catch {
                    failures.append("\(suite.name)#\(i): \(c.template): threw \(error)")
                }
            }
        }
        XCTAssertEqual(count, 10, "expected 10 level 1-2 cases")
        if !failures.isEmpty {
            XCTFail("\(failures.count) level 1-2 cases failed:\n" +
                    failures.prefix(10).joined(separator: "\n"))
        }
    }
}
