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
        let values = c.variables.mapValues { URITemplate.Value.from($0) }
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
                        let values = c.variables.mapValues { URITemplate.Value.from($0) }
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
                        let values = c.variables.mapValues { URITemplate.Value.from($0) }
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
    }

    func testExtendedTests() throws {
        var failures: [String] = []
        var count = 0
        let cases = try SuiteLoader.load("extended-tests.json")
        for (i, c) in cases.enumerated() {
            count += 1
            do {
                if try !matches(c) {
                    let t = try URITemplate(c.template)
                    let values = c.variables.mapValues { URITemplate.Value.from($0) }
                    let result = try t.expand(with: values)
                    failures.append("#\(i): \(c.template): got \(result), want \(c.expected)")
                }
            } catch {
                failures.append("#\(i): \(c.template): threw \(error)")
            }
        }
        XCTAssertEqual(count, 53, "expected 53 extended cases")
        if !failures.isEmpty {
            XCTFail("\(failures.count) extended cases failed:\n" +
                    failures.prefix(20).joined(separator: "\n"))
        }
    }

    func testNegativeTests() throws {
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

    /// spec-examples-by-section.json declares no levels, so the level-based
    /// tests above skip it; assert every one of its cases here.
    func testSpecExamplesBySection() throws {
        var failures: [String] = []
        var count = 0
        let cases = try SuiteLoader.load("spec-examples-by-section.json")
        for (i, c) in cases.enumerated() where !c.negative {
            count += 1
            do {
                let t = try URITemplate(c.template)
                let result = try t.expand(with: c.variables.mapValues { URITemplate.Value.from($0) })
                if !c.expected.contains(result) {
                    failures.append("#\(i): \(c.template): got \(result), want \(c.expected)")
                }
            } catch {
                failures.append("#\(i): \(c.template): threw \(error)")
            }
        }
        XCTAssertEqual(count, 117, "expected 117 by-section cases")
        if !failures.isEmpty {
            XCTFail("\(failures.count) by-section cases failed:\n" + failures.prefix(20).joined(separator: "\n"))
        }
    }
}
