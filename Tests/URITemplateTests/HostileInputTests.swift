import Foundation
import XCTest
@testable import URITemplate

final class HostileInputTests: XCTestCase {
    // MARK: Matching round-trips

    func testMatchBacktracksOverReservedSlash() throws {
        let t = try URITemplate("{+a}/{b}")
        let m = try XCTUnwrap(try t.match("x/y/z"))
        XCTAssertEqual(m["a"], .string("x/y"))
        XCTAssertEqual(m["b"], .string("z"))
        XCTAssertEqual(try t.expand(with: m), "x/y/z")
    }

    func testMatchRejectsUnencodedSlashInSimpleExpansion() throws {
        XCTAssertNil(try URITemplate("{a}").match("x/y"))
        XCTAssertNil(try URITemplate("/{a}-{b}").match("/x/y-z/w"))
        XCTAssertNil(try URITemplate("{a*}").match("x/y"))
    }

    func testLenientMatchAcceptsLooselyEncodedURIs() throws {
        let q = try URITemplate("/search{?q}")
        XCTAssertEqual(try q.match("/search?q=a+b")?["q"], .string("a+b"))
        XCTAssertNil(try q.matchStrict("/search?q=a+b"))
        let u = try URITemplate("/go{?u}")
        XCTAssertEqual(try u.match("/go?u=https://example.com/x")?["u"], .string("https://example.com/x"))
        XCTAssertNil(try u.matchStrict("/go?u=https://example.com/x"))
        let a = try URITemplate("/users/{id}")
        XCTAssertEqual(try a.match("/users/%41")?["id"], .string("A"))
        XCTAssertNil(try a.matchStrict("/users/%41"))
        XCTAssertEqual(try a.match("/users/\u{E9}t\u{E9}")?["id"], .string("\u{E9}t\u{E9}"))
        XCTAssertNil(try a.matchStrict("/users/\u{E9}t\u{E9}"))
        // Strict results are unchanged, and separators still separate.
        XCTAssertEqual(try a.match("/users/x%20y")?["id"], .string("x y"))
        XCTAssertNil(try URITemplate("/{a}/{b}").match("/x/y/z"))
        XCTAssertNil(try URITemplate("{a}/{a}").match("x/y"))
        XCTAssertNil(try URITemplate("{?a}").match("?b=1"))
    }

    func testMatchRejectsLoneAndSplitPercent() throws {
        XCTAssertNil(try URITemplate("{a}").match("100%"))
        XCTAssertNil(try URITemplate("{a}").match("%zz"))
        let t = try URITemplate("{a}41")
        XCTAssertNil(try t.match("x%41")) // literal would split the triplet
    }

    func testEveryMatchRoundTrips() throws {
        let cases: [(String, [String])] = [
            ("{+a}/{b}", ["x/y/z", "x/y", "/"]),
            ("{a}.{b}", ["x.y.z", "x.y", "."]),
            ("/{a}-{b}", ["/x-y-z", "/x-y"]),
            ("{+a}/{+b}/c", ["p/q/r/c", "/c", "a/c/c"]),
            ("{v:1}", ["abc", "a", ""]),
            ("/x/{v:2}/{w}", ["/x/abc/y", "/x/ab/y", "/x/%C3%A9%C3%A9/y"]),
        ]
        for (tpl, uris) in cases {
            let t = try URITemplate(tpl)
            for uri in uris {
                guard let m = try t.matchStrict(uri) else { continue }
                XCTAssertEqual(try t.expand(with: m), uri, "\(tpl) on \(uri)")
            }
        }
    }

    func testBacktrackingOnHostileInputIsBounded() throws {
        let t = try URITemplate("{+a}/{+b}/{+c}/{+d}/{+e}/{+f}/z")
        let uri = String(repeating: "/", count: 300) + "q"
        let start = Date()
        XCTAssertNil(try t.match(uri))
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }

    /// Deterministic counterpart of the timing test: the hostile input is
    /// rejected by the search itself, well inside the work budget, rather
    /// than by running the budget out.
    func testHostileInputStaysInsideWorkBudget() throws {
        let t = try URITemplate("{+a}/{+b}/{+c}/{+d}/{+e}/{+f}/z")
        let uri = String(repeating: "/", count: 300) + "q"
        var engine = MatchEngine(template: t, uri: uri)
        XCTAssertNil(try engine.run())
        XCTAssertGreaterThan(engine.work, 0)
        XCTAssertLessThan(engine.work, engine.budget / 2)
    }

    func testLongTemplateMatchDoesNotOverflowStack() throws {
        let n = 20_000
        let t = try URITemplate(String(repeating: "{a}/", count: n))
        let uri = String(repeating: "x/", count: n)
        XCTAssertNotNil(try t.match(uri))
    }

    // MARK: Prefix counts code points

    func testPrefixCountsCodePoints() throws {
        let t = try URITemplate("{v:1}")
        XCTAssertEqual(try t.expand(with: ["v": URITemplate.Value.string("e\u{301}x")]), "e")
        XCTAssertEqual(try t.expand(with: ["v": URITemplate.Value.string("\u{1F1FA}\u{1F1F8}")]), "%F0%9F%87%BA")
        let t2 = try URITemplate("{v:2}")
        XCTAssertEqual(try t2.expand(with: ["v": URITemplate.Value.string("e\u{301}x")]), "e%CC%81")
    }

    func testPrefixOnUndefinedIsSkipped() throws {
        XCTAssertEqual(try URITemplate("a{u:3}b").expand(with: [String: URITemplate.Value]()), "ab")
    }

    // MARK: Encoding speed

    func testEncodingLargeValueIsFast() throws {
        let value = String(repeating: "é", count: 200_000)
        let start = Date()
        let out = try URITemplate("{v}").expand(with: ["v": URITemplate.Value.string(value)])
        XCTAssertEqual(out.count, 200_000 * 6)
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }

    func testEncodingKeepsLowercaseAndTripletBehaviour() throws {
        XCTAssertEqual(try URITemplate("{v}").expand(with: ["v": URITemplate.Value.string("a b\u{FF}%")]), "a%20b%C3%BF%25")
        XCTAssertEqual(try URITemplate("{+v}").expand(with: ["v": URITemplate.Value.string("%2f%2")]), "%2f%252")
    }

    // MARK: JSON helper

    func testDeepJSONThrowsInsteadOfOverflowing() {
        let text = String(repeating: "[", count: 100_000)
        var parser = OrderedJSONParser(text)
        XCTAssertThrowsError(try parser.parse()) {
            XCTAssertEqual($0 as? JSONError, .tooDeep)
        }
    }

    func testJSONLoneSurrogateThrows() {
        for text in ["\"\\ud800\"", "\"\\udc00\"", "\"\\ud800\\u0041\""] {
            var parser = OrderedJSONParser(text)
            XCTAssertThrowsError(try parser.parse(), text)
        }
        for text in ["\"\\u+041\"", "\"\\u-041\"", "\"\\ud800\\u+c00\""] {
            var parser = OrderedJSONParser(text)
            XCTAssertThrowsError(try parser.parse(), text)
        }
        var ok = OrderedJSONParser("\"\\ud83d\\ude00\"")
        XCTAssertEqual(try ok.parse().stringValue, "\u{1F600}")
    }

    func testJSONTruncatedObjectThrows() {
        var parser = OrderedJSONParser("{\"a\"")
        XCTAssertThrowsError(try parser.parse())
    }

    struct Nest: Encodable {
        let depth: Int
        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            if depth == 0 { try c.encode("x") } else { try c.encode([Nest(depth: depth - 1)]) }
        }
    }
    struct Wrapper: Encodable { let k: Nest }

    func testDeepEncodableThrowsValueError() {
        XCTAssertThrowsError(try URITemplate.Value.values(from: Wrapper(k: Nest(depth: 400)))) { error in
            XCTAssertEqual(error as? ValueError, .nestingTooDeep, "\(error)")
        }
    }

    // MARK: Sendable

    func testPublicTypesAreSendable() {
        func requireSendable<T: Sendable>(_: T.Type) {}
        requireSendable(URITemplate.self)
        requireSendable(URITemplate.Value.self)
        requireSendable(AssocEntry.self)
        requireSendable(ParsedTemplate.self)
        requireSendable(URITemplate.Expression.self)
        requireSendable(VarSpec.self)
        requireSendable(TemplateError.self)
        requireSendable(ExpansionError.self)
        requireSendable(MatchError.self)
        requireSendable(ValueError.self)
    }
}
