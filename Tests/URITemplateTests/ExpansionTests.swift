import XCTest
@testable import URITemplate

/// M4: levels 1-4 expansion against the vendored uritemplate-test suite.
///
/// Runs every case in the spec-examples.json and spec-examples-by-section.json
/// suites and checks that the expansion matches ANY of the acceptable results
/// (associative arrays have no fixed order, so a case may list several).
final class ExpansionTests: XCTestCase {

    /// Expands one case and returns true if the result matches any acceptable
    /// expected string.
    private func matches(_ c: ConformanceCase) throws -> Bool {
        let t = try URITemplate(c.template)
        let values = c.variables.mapValues { Value.from($0) }
        let result = try t.expand(with: values)
        return c.expected.contains(result)
    }

    func testLevel12Expansion() throws {
        var failures: [String] = []
        var count = 0
        for suite in SuiteLoader.suites where suite.name != "negative-tests.json" {
            let cases = try SuiteLoader.load(suite.name)
            for (i, c) in cases.enumerated() where c.level == 1 || c.level == 2 {
                count += 1
                do {
                    if try !matches(c) {
                        let t = try URITemplate(c.template)
                        let values = c.variables.mapValues { Value.from($0) }
                        let result = try t.expand(with: values)
                        failures.append("\(suite.name)#\(i): \(c.template): got \(result), want \(c.expected)")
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

    func testLevel34Expansion() throws {
        var failures: [String] = []
        var count = 0
        for suite in SuiteLoader.suites where suite.name == "spec-examples.json" || suite.name == "spec-examples-by-section.json" {
            let cases = try SuiteLoader.load(suite.name)
            for (i, c) in cases.enumerated() where c.level == 3 || c.level == 4 {
                count += 1
                do {
                    if try !matches(c) {
                        let t = try URITemplate(c.template)
                        let values = c.variables.mapValues { Value.from($0) }
                        let result = try t.expand(with: values)
                        failures.append("\(suite.name)#\(i): \(c.template): got \(result), want \(c.expected)")
                    }
                } catch {
                    failures.append("\(suite.name)#\(i): \(c.template): threw \(error)")
                }
            }
        }
        if !failures.isEmpty {
            XCTFail("\(failures.count) level 3-4 cases failed:\n" +
                    failures.prefix(20).joined(separator: "\n"))
        }
        // spec-examples.json has 16 level-3 + 41 level-4 = 57.
        // spec-examples-by-section.json has its own level 3/4 cases.
        XCTAssertGreaterThan(count, 0, "expected level 3-4 cases")
    }
}
