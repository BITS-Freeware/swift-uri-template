import Foundation
import XCTest
@testable import URITemplate

/// Regression tests for the 0.2.0 review.
final class ReviewTests: XCTestCase {
    private func expand(_ template: String, _ values: [String: URITemplate.Value]) throws -> String {
        try URITemplate(template).expand(with: values)
    }

    private func parseError(_ template: String) -> TemplateError? {
        do {
            _ = try URITemplate(template)
            return nil
        } catch {
            return error as? TemplateError
        }
    }

    // MARK: - Expansion

    /// RFC 6570 section 3.2.1: a pair is always "name=value" when the
    /// operator is not a named one, even with an empty value.
    func testExplodedPairsWithEmptyValuesKeepTheEqualsSign() throws {
        let values: [String: URITemplate.Value] = ["a": ["x": "", "y": "1"]]
        XCTAssertEqual(try expand("{a*}", values), "x=,y=1")
        XCTAssertEqual(try expand("{+a*}", values), "x=,y=1")
        XCTAssertEqual(try expand("{#a*}", values), "#x=,y=1")
        XCTAssertEqual(try expand("{.a*}", values), ".x=.y=1")
        XCTAssertEqual(try expand("{/a*}", values), "/x=/y=1")
        // The named operators follow their "ifemp" column.
        XCTAssertEqual(try expand("{;a*}", values), ";x;y=1")
        XCTAssertEqual(try expand("{?a*}", values), "?x=&y=1")
        XCTAssertEqual(try expand("{&a*}", values), "&x=&y=1")
    }

    func testExplodedPairsWithEmptyValuesMatchBack() throws {
        let values: [String: URITemplate.Value] = ["a": ["x": "", "y": "1"]]
        for template in ["{a*}", "{+a*}", "{#a*}", "{.a*}", "{/a*}", "{;a*}", "{?a*}", "{&a*}"] {
            let parsed = try URITemplate(template)
            XCTAssertEqual(try parsed.matchStrict(try parsed.expand(with: values)), values, template)
        }
        XCTAssertEqual(try URITemplate("{a*}").matchStrict("x"), ["a": "x"])
    }

    /// RFC 6570 section 3.2.1: a prefix does not split triplets that encode
    /// one code point.
    func testPrefixKeepsTripletsWholeInReservedExpansion() throws {
        let values: [String: URITemplate.Value] = ["v": "a%20b", "e": "%C3%A9x", "bad": "%C3x%ZZ"]
        XCTAssertEqual(try expand("{+v:1}", values), "a")
        XCTAssertEqual(try expand("{+v:2}", values), "a%20")
        XCTAssertEqual(try expand("{#v:3}", values), "#a%20b")
        XCTAssertEqual(try expand("{+e:1}", values), "%C3%A9")
        XCTAssertEqual(try expand("{+e:2}", values), "%C3%A9x")
        XCTAssertEqual(try expand("{+bad:1}", values), "%C3")
        XCTAssertEqual(try expand("{+bad:3}", values), "%C3x%25")
        // Elsewhere a "%" in a value is an ordinary character.
        XCTAssertEqual(try expand("{v:2}", values), "a%25")
        XCTAssertEqual(try expand("{?v:3}", values), "?v=a%252")
    }

    func testPrefixWithTripletsMatchesBack() throws {
        let template = try URITemplate("{+v:2}/x")
        XCTAssertEqual(try template.matchStrict("a%2F/x"), ["v": "a%2F"])
        XCTAssertNil(try template.matchStrict("a%2Fb/x"))
    }

    // MARK: - Parsing

    /// A combining mark joins the character before it into one Swift
    /// `Character`, which must not hide the template's syntax.
    func testCombiningMarksDoNotHideSyntax() throws {
        XCTAssertEqual(try expand("{a}\u{301}", ["a": "x"]), "x%CC%81")
        XCTAssertEqual(try expand("x{a}\u{301}{b}", ["a": "1", "b": "2"]), "x1%CC%812")
        XCTAssertEqual(parseError("a{\u{301}b}"), TemplateError(
            kind: .badVarName, position: 2, template: "a{\u{301}b}"))
        XCTAssertEqual(parseError("a}\u{301}")?.kind, .unmatchedClosingBrace)
        XCTAssertEqual(try expand("%41\u{301}", [:]), "%41%CC%81")
    }

    func testErrorsCarryTheWholeTemplate() throws {
        XCTAssertEqual(parseError("/x/{a,b:0}"), TemplateError(
            kind: .badPrefix, position: 7, template: "/x/{a,b:0}"))
        XCTAssertEqual(parseError("/x/{a,-}"), TemplateError(
            kind: .badVarName, position: 6, template: "/x/{a,-}"))
        XCTAssertEqual(parseError("/x/{a,,b}"), TemplateError(
            kind: .emptyVarSpec, position: 6, template: "/x/{a,,b}"))
        XCTAssertEqual(parseError("👍🏽{a*b}"), TemplateError(
            kind: .badModifier, position: 4, template: "👍🏽{a*b}"))
    }

    func testPrefixLengthsAreASCIIDigits() throws {
        XCTAssertEqual(try URITemplate("{a:9999}").parsed.expressions[0].varspecs[0].prefix, 9999)
        for template in ["{a:}", "{a:0}", "{a:01}", "{a:10000}", "{a:٣}", "{a:+1}"] {
            XCTAssertEqual(parseError(template)?.kind, .badPrefix, template)
        }
        for template in ["{a:2*}", "{a:2:3}", "{a:2٣}", "{a**}"] {
            XCTAssertEqual(parseError(template)?.kind, .badModifier, template)
        }
    }

    func testVariableNames() throws {
        let template = try URITemplate("/{b}/{a*,b:3}{?c.d,a}")
        XCTAssertEqual(template.variableNames, ["b", "a", "c.d"])
        XCTAssertEqual("\(template)", "/{b}/{a*,b:3}{?c.d,a}")
        XCTAssertEqual(Set([template, try URITemplate("/{b}/{a*,b:3}{?c.d,a}")]).count, 1)
    }

    // MARK: - Values from Encodable types

    private struct Search: Encodable {
        var ids: [Int] = [1, 2]
        var flags: [Bool?] = [true, nil]
        var missing: String?
        var big = UInt64.max
        var half = 0.5
        var tenth = 0.1
        var price = Decimal(string: "1234567890.12345678901")
        var pairs: [String: Int?] = ["z": 1, "b": nil, "a": 3, "m": 2]
        var mark = "\u{301}x"
    }

    func testValuesFromEncodableKeepNumbersAndSkipNulls() throws {
        struct Null: Encodable {
            func encode(to encoder: Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encodeNil()
            }
        }
        let values = try URITemplate.Value.values(from: Search())
        XCTAssertEqual(values["ids"], ["1", "2"])
        XCTAssertEqual(values["flags"], ["true"])
        XCTAssertNil(values["missing"])
        XCTAssertEqual(values["big"], "18446744073709551615")
        XCTAssertEqual(values["half"], "0.5")
        XCTAssertEqual(values["tenth"], "0.1")
        XCTAssertEqual(values["price"], "1234567890.12345678901")
        XCTAssertEqual(values["mark"], "\u{301}x")
        XCTAssertEqual(try URITemplate.Value.values(from: ["a": Null()]), [:])
    }

    /// The order must not change between runs, so pairs are sorted.
    func testValuesFromEncodableSortPairs() throws {
        let values = try URITemplate.Value.values(from: Search())
        XCTAssertEqual(values["pairs"], ["a": "3", "m": "2", "z": "1"])
    }

    func testNumberText() {
        XCTAssertEqual(URITemplate.Value.numberText("0.10000000000000001"), "0.1")
        XCTAssertEqual(URITemplate.Value.numberText("12345678901234567890"), "12345678901234567890")
        XCTAssertEqual(URITemplate.Value.numberText("-0.25"), "-0.25")
        XCTAssertEqual(URITemplate.Value.numberText("1e+20"), "1e+20")
    }
}
