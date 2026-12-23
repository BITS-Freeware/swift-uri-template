import Foundation
import XCTest
@testable import URITemplate

/// Strict matching must never return bindings that fail to re-expand to the
/// URI (up to the case of percent-encoding hex digits, RFC 3986 section
/// 6.2.2.1).
final class MatchRoundTripTests: XCTestCase {

    /// Asserts that `matchStrict` either returns nil or bindings that
    /// round-trip, and that lenient `match` does not trap.
    static func assertRoundTripOrNil(_ t: URITemplate, _ uri: String,
                                     file: StaticString = #filePath, line: UInt = #line) {
        _ = try? t.match(uri)
        guard let m = try? t.matchStrict(uri) else { return }
        do {
            let back = try t.expand(with: m)
            XCTAssertEqual(normalizedHexCase(back), normalizedHexCase(uri),
                           "\(t.template) on \(uri) bound \(m)", file: file, line: line)
        } catch {
            XCTFail("\(t.template) on \(uri): re-expansion threw \(error)", file: file, line: line)
        }
    }

    static func normalizedHexCase(_ s: String) -> String {
        var out: [UInt8] = []
        var pending = 0
        for b in s.utf8 {
            if pending > 0, (0x61...0x66).contains(b) { out.append(b - 0x20) } else { out.append(b) }
            pending = b == 0x25 ? 2 : max(0, pending - 1)
        }
        return String(decoding: out, as: UTF8.self)
    }

    private func m(_ template: String, _ uri: String) throws -> [String: URITemplate.Value]? {
        let t = try URITemplate(template)
        let result = try t.matchStrict(uri)
        Self.assertRoundTripOrNil(t, uri)
        return result
    }

    func testUnproducibleURIsDoNotMatch() throws {
        let cases: [(String, String)] = [
            ("/{a}", "/%FF"),          // not UTF-8
            ("{a}", "%41"),            // unreserved byte is never encoded
            ("{a}", "x=y"),            // `=` only appears in exploded assocs
            ("{/a}", "/x/y"),          // non-exploded value cannot hold `/`
            ("{;a}", ";b=1"),          // wrong name
            ("{?a}", "?b=1"),
            ("{?a}", "?a"),            // `?` form always has `=`
            ("{?a}", "?"),
            ("{a:3}", "abcdef"),       // longer than the prefix
            ("{a}/{a}", "x/y"),        // one variable, two values
            ("{&a}", "&a=1?b"),        // raw `?` inside a value
        ]
        for (tpl, uri) in cases {
            XCTAssertNil(try m(tpl, uri), "\(tpl) on \(uri)")
        }
    }

    func testLegitimateURIsMatchAndRoundTrip() throws {
        XCTAssertEqual(try m("{a,b}", "x,y"), ["a": .string("x"), "b": .string("y")])
        XCTAssertEqual(try m("{a,b}", "x")?["a"], .string("x"))
        XCTAssertEqual(try m("{?x,y}", "?x=1")?["x"], .string("1"))
        XCTAssertEqual(try m("{?x,y}", "?y=2")?["y"], .string("2"))
        XCTAssertEqual(try m("{?x,y}", "?y=2")?["x"] ?? .undefined, .undefined)
        XCTAssertEqual(try m("{a*}", "x=y")?["a"], .assoc([AssocEntry(name: "x", value: "y")]))
        XCTAssertEqual(try m("{a*}", "x%3Dy,z")?["a"], .list(["x=y", "z"]))
        XCTAssertEqual(try m("{.a}", ".x.y")?["a"], .string("x.y"))
        XCTAssertEqual(try m("{a}{.b}", "xyz")?["a"], .string("xyz"))
        XCTAssertNotNil(try m("{+a}{.b}", "x.y/z.w"))
        XCTAssertEqual(try m("{+a}{.b}{.c}-", ";-")?["a"], .string(";"))
        XCTAssertEqual(try m("{+a}", "%2F")?["a"], .string("%2F"))
        XCTAssertEqual(try m("{+a}", "%2541")?["a"], .string("%2541"))
        XCTAssertEqual(try m("{+a}", "a%20b%C3%A9")?["a"], .string("a b\u{E9}"))
        XCTAssertEqual(try m("{?a*}", "?x=%20&y=2")?["a"],
                       .assoc([AssocEntry(name: "x", value: " "), AssocEntry(name: "y", value: "2")]))
        XCTAssertEqual(try m("{a}/{a}", "x/x")?["a"], .string("x"))
        XCTAssertEqual(try m("{a}", "a%2fb")?["a"], .string("a/b"))
        XCTAssertEqual(try m("{a:3}/{a}", "abc/abcdef")?["a"], .string("abcdef"))
        XCTAssertEqual(try m("{;a}", ";a=1,2")?["a"], .list(["1", "2"]))
    }

    func testAmbiguousTemplateThrowsWhateverTheURI() {
        XCTAssertThrowsError(try URITemplate("x{a}{b}").match("y"))
    }

    func testBacktrackingWorkIsBoundedInLength() throws {
        let t = try URITemplate("{+a}/{+b}/{+c}!")
        let uri = String(repeating: "/", count: 100_000)
        let start = Date()
        XCTAssertNil(try t.match(uri))
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }
}
