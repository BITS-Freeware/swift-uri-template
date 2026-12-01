import XCTest
@testable import URITemplate

/// M1 unit tests: one per grammar rule in RFC 6570 section 2. The vendored
/// negative suite (checked by ConformanceHarnessTests) covers the combined
/// cases; these pin down the individual rules and error positions.
final class ParserTests: XCTestCase {

    // MARK: Helpers

    /// Parses `template` and fails the test if it succeeds.
    @discardableResult
    private func assertParseFails(_ template: String,
                                  kind: TemplateError.Kind,
                                  position: Int? = nil,
                                  file: StaticString = #filePath,
                                  line: UInt = #line) -> TemplateError {
        do {
            _ = try URITemplateParser.parse(template)
            XCTFail("expected \(kind) for \"\(template)\"", file: file, line: line)
            return TemplateError(kind: kind, position: 0, template: template)
        } catch let e as TemplateError {
            XCTAssertEqual(e.kind, kind, "for \"\(template)\"", file: file, line: line)
            if let position { XCTAssertEqual(e.position, position, "for \"\(template)\"", file: file, line: line) }
            return e
        } catch {
            XCTFail("expected TemplateError \(kind) for \"\(template)\", got \(error)", file: file, line: line)
            return TemplateError(kind: kind, position: 0, template: template)
        }
    }

    // MARK: Literals

    func testPlainLiteral() throws {
        let p = try URITemplateParser.parse("hello world")
        XCTAssertEqual(p.parts.count, 1)
        guard case .literal(let s)? = p.parts.first else { return XCTFail() }
        XCTAssertEqual(s, "hello world")
        XCTAssertTrue(p.expressions.isEmpty)
    }

    func testLiteralPercentEncodedTripletKeptVerbatim() throws {
        let p = try URITemplateParser.parse("a%20b")
        guard case .literal(let s)? = p.parts.first else { return XCTFail() }
        XCTAssertEqual(s, "a%20b")
    }

    func testBadPercentEncodingInLiteral() {
        assertParseFails("a%2g", kind: .badPercentEncoding, position: 1)
        assertParseFails("a%", kind: .badPercentEncoding, position: 1)
    }

    // MARK: Expressions and operators

    func testSimpleExpression() throws {
        let p = try URITemplateParser.parse("{var}")
        XCTAssertEqual(p.expressions.count, 1)
        let e = p.expressions[0]
        XCTAssertNil(e.op)
        XCTAssertEqual(e.varspecs.count, 1)
        XCTAssertEqual(e.varspecs[0].name, "var")
        XCTAssertNil(e.varspecs[0].prefix)
        XCTAssertFalse(e.varspecs[0].explode)
    }

    func testAllSevenOperators() throws {
        let expected: [(String, Operator)] = [
            ("{+var}", .plus), ("{#var}", .hash), ("/{.var}", .dot),
            ("/{/var}", .slash), ("/{;var}", .semicolon),
            ("?{?var}", .question), ("&{&var}", .ampersand),
        ]
        for (template, op) in expected {
            let p = try URITemplateParser.parse(template)
            XCTAssertEqual(p.expressions.first?.op, op, template)
        }
    }

    func testReservedOperatorsRejected() {
        for op in ["=", ",", "!", "@", "|"] {
            assertParseFails("{\(op)var}", kind: .reservedOperator, position: 1)
        }
    }

    func testDoubleQuestionMarkRejected() {
        // The first "?" is the question operator; the second starts a
        // varspec that is not a varchar.
        assertParseFails("{??var}", kind: .badVarName, position: 2)
    }

    // MARK: Variable lists

    func testMultipleVariables() throws {
        let p = try URITemplateParser.parse("{a,b,c}")
        let names = p.expressions[0].varspecs.map(\.name)
        XCTAssertEqual(names, ["a", "b", "c"])
    }

    func testEmptyVariableListRejected() {
        assertParseFails("ab{}", kind: .emptyVariableList, position: 3)
    }

    func testEmptyVarSpecRejected() {
        // A trailing or middle empty segment is an empty varspec.
        for t in ["{a,}", "{a,,b}"] {
            assertParseFails(t, kind: .emptyVarSpec)
        }
        // A leading comma is a reserved operator, not an empty varspec.
        assertParseFails("{,a}", kind: .reservedOperator, position: 1)
    }

    // MARK: Modifiers

    func testPrefixModifier() throws {
        let p = try URITemplateParser.parse("{var:10}")
        XCTAssertEqual(p.expressions[0].varspecs[0].prefix, 10)
    }

    func testPrefixBounds() throws {
        // 1 and 9999 are valid; 0, leading zero, 10000 and empty are not.
        for good in ["{var:1}", "{var:9999}"] {
            XCTAssertNoThrow(try URITemplateParser.parse(good), good)
        }
        for bad in ["{var:0}", "{var:01}", "{var:10000}", "{var:}"] {
            assertParseFails(bad, kind: .badPrefix)
        }
    }

    func testPrefixWithNonDigitsRejected() {
        assertParseFails("{var:prefix}", kind: .badPrefix)
    }

    func testExplodeModifier() throws {
        let p = try URITemplateParser.parse("{var*}")
        XCTAssertTrue(p.expressions[0].varspecs[0].explode)
        XCTAssertNil(p.expressions[0].varspecs[0].prefix)
    }

    func testModifierCombinationsRejected() {
        // A valid prefix followed by more text (":2*", ":1?") is a second
        // modifier, which is not allowed.
        for t in ["{var:2*}", "{var:1?}"] {
            assertParseFails(t, kind: .badModifier)
        }
        // A bare "*" is a valid explode modifier; "*:" after a prefix is not.
        XCTAssertNoThrow(try URITemplateParser.parse("{var*}"))
        assertParseFails("{var:*}", kind: .badPrefix)
    }

    // MARK: Variable names

    func testVarNameRules() throws {
        // Dots are allowed between varchars; percent-encoded triplets too.
        for good in ["{x.y}", "{x.%20y}", "{%7Bid}", "{_a1}"] {
            let p = try URITemplateParser.parse(good)
            XCTAssertEqual(p.expressions[0].varspecs[0].name,
                           String(good.dropFirst().dropLast()), good)
        }
        // Spaces, hyphens, dollar signs and bare dots are not varchars.
        for bad in ["{with space}", "{ leading_space}", "{trailing_space }",
                    "{$var}", "{default-graph-uri}", "{~thing}",
                    "{x.}", "{x..y}"] {
            assertParseFails(bad, kind: .badVarName)
        }
    }

    func testBadPercentEncodingInVarName() {
        assertParseFails("{%2x}", kind: .badVarName)
    }

    // MARK: Brace structure

    func testUnterminatedExpression() {
        assertParseFails("{var", kind: .unterminatedExpression, position: 0)
    }

    func testUnmatchedClosingBrace() {
        assertParseFails("a}b", kind: .unmatchedClosingBrace, position: 1)
    }

    // MARK: Mixed templates

    func testMixedLiteralsAndExpressions() throws {
        let p = try URITemplateParser.parse("/a/{b}/c{?d,e:2}")
        XCTAssertEqual(p.parts.count, 4)
        XCTAssertEqual(p.expressions.count, 2)
        XCTAssertEqual(p.expressions[0].varspecs.map(\.name), ["b"])
        XCTAssertEqual(p.expressions[1].op, .question)
        XCTAssertEqual(p.expressions[1].varspecs.map(\.name), ["d", "e"])
        XCTAssertEqual(p.expressions[1].varspecs[1].prefix, 2)
        XCTAssertFalse(p.expressions[1].varspecs[1].explode)
    }

    // MARK: Expansion guards (level 1-2)

    func testPrefixOnCompositeValueThrows() {
        let t = try! URITemplate("{keys:1}")
        XCTAssertThrowsError(try t.expand(with: ["keys": .list(["a", "b"])])) {
            XCTAssertEqual($0 as? ExpansionError, .unsupportedModifier)
        }
    }

    func testPrefixOnStringValueThrows() {
        let t = try! URITemplate("{var:1}")
        XCTAssertThrowsError(try t.expand(with: ["var": .string("hello")])) {
            XCTAssertEqual($0 as? ExpansionError, .unsupportedModifier)
        }
    }
}
