import XCTest
@testable import URITemplate

final class MatchingTests: XCTestCase {

    // MARK: - Helpers

    /// A deterministic LCG so the round-trip test is reproducible.
    struct SeededRNG {
        private var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state >> 33
        }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    }

    /// Unreserved characters only, so values never contain a delimiter or a
    /// percent sign (which would make matching ambiguous).
    let unreserved = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    /// Valid varname characters (RFC 6570: `*( ALPHA / DIGIT / "_" /
    /// pct-encoded )`). Lowercase and digits only, so a name is disjoint
    /// from the uppercase literals and never contains a delimiter.
    let varnameChars = Array("abcdefghijklmnopqrstuvwxyz0123456789_")

    /// Generates a value that is unambiguous for the given operator.
    ///
    /// Values use only lowercase letters, so they never contain an operator
    /// separator (`,`, `.`, `/`, `;`, `?`, `&`, `=`) or a percent sign. For
    /// non-explode positional operators a list and an assoc both render as
    /// separator-joined items, so a list is restricted to an odd count (an
    /// assoc always yields an even count) and an assoc to at least two
    /// entries. Named operators (`;`, `?`, `&`) get string values only, since
    /// a list and an assoc there are only distinguishable by their names and
    /// random names can collide.
    func makeValue(_ rng: inout SeededRNG, op: URITemplate.Operator?) -> URITemplate.Value {
        let lower = Array("abcdefghijklmnopqrstuvwxyz")
        func word(_ n: Int) -> String {
            (0..<n).map { _ in String(lower[rng.below(lower.count)]) }.joined()
        }
        if op == .semicolon || op == .question || op == .ampersand {
            return .string(word(1 + rng.below(8)))
        }
        let kind = rng.below(3)
        switch kind {
        case 0:
            return .string(word(1 + rng.below(8)))
        case 1:
            // List. Odd count >= 3 so it cannot be mistaken for an assoc.
            let count = 3 + 2 * rng.below(3)
            return .list((0..<count).map { _ in word(1 + rng.below(5)) })
        default:
            // Assoc. At least two entries so the item count is >= 4.
            let count = 2 + rng.below(2)
            let entries = (0..<count).map { _ -> AssocEntry in
                AssocEntry(name: word(1 + rng.below(4)), value: word(1 + rng.below(4)))
            }
            return .assoc(entries)
        }
    }

    // MARK: - Per-operator round-trips

    func testRoundTripDefault() throws {
        let t = try URITemplate("{a}")
        let uri = try t.expand(with: ["a": "hello"])
        XCTAssertEqual(uri, "hello")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("hello"))
    }

    func testRoundTripPlus() throws {
        let t = try URITemplate("{+a}")
        let uri = try t.expand(with: ["a": "a b/c"])
        XCTAssertEqual(uri, "a%20b/c")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("a b/c"))
    }

    func testRoundTripHash() throws {
        let t = try URITemplate("{#a}")
        let uri = try t.expand(with: ["a": "frag"])
        XCTAssertEqual(uri, "#frag")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("frag"))
    }

    func testRoundTripDot() throws {
        let t = try URITemplate("{.a}")
        let uri = try t.expand(with: ["a": "com"])
        XCTAssertEqual(uri, ".com")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("com"))
    }

    func testRoundTripSlash() throws {
        let t = try URITemplate("{/a}")
        let uri = try t.expand(with: ["a": "path"])
        XCTAssertEqual(uri, "/path")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("path"))
    }

    func testRoundTripSemicolon() throws {
        let t = try URITemplate("{;a}")
        let uri = try t.expand(with: ["a": "v"])
        XCTAssertEqual(uri, ";a=v")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("v"))
    }

    func testRoundTripQuestion() throws {
        let t = try URITemplate("{?a}")
        let uri = try t.expand(with: ["a": "v"])
        XCTAssertEqual(uri, "?a=v")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("v"))
    }

    func testRoundTripAmpersand() throws {
        let t = try URITemplate("{&a}")
        let uri = try t.expand(with: ["a": "v"])
        XCTAssertEqual(uri, "&a=v")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("v"))
    }

    // MARK: - Composite values

    func testRoundTripListDefault() throws {
        let t = try URITemplate("{a}")
        let uri = try t.expand(with: ["a": ["x", "y"]])
        XCTAssertEqual(uri, "x,y")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .list(["x", "y"]))
    }

    func testRoundTripListExplodePlus() throws {
        let t = try URITemplate("{+a*}")
        let uri = try t.expand(with: ["a": ["x", "y"]])
        XCTAssertEqual(uri, "x,y")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .list(["x", "y"]))
    }

    func testRoundTripAssocExplodePlus() throws {
        let t = try URITemplate("{+a*}")
        let uri = try t.expand(with: ["a": ["k1": "v1", "k2": "v2"]])
        XCTAssertEqual(uri, "k1=v1,k2=v2")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .assoc([.init(name: "k1", value: "v1"), .init(name: "k2", value: "v2")]))
    }

    func testRoundTripAssocDefault() throws {
        let t = try URITemplate("{a}")
        let uri = try t.expand(with: ["a": ["k1": "v1", "k2": "v2"]])
        XCTAssertEqual(uri, "k1,v1,k2,v2")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .assoc([.init(name: "k1", value: "v1"), .init(name: "k2", value: "v2")]))
    }

    // MARK: - Multiple expressions separated by literals

    func testRoundTripTwoExpressionsLiteral() throws {
        let t = try URITemplate("{a}-{b}")
        let uri = try t.expand(with: ["a": "x", "b": "y"])
        XCTAssertEqual(uri, "x-y")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("x"))
        XCTAssertEqual(m?["b"], .string("y"))
    }

    func testRoundTripQuestionThenAmpersand() throws {
        let t = try URITemplate("{?a}&{&b}")
        let uri = try t.expand(with: ["a": "x", "b": "y"])
        XCTAssertEqual(uri, "?a=x&&b=y")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("x"))
        XCTAssertEqual(m?["b"], .string("y"))
    }

    // MARK: - Non-matching URIs return nil

    func testNonMatchingReturnsNil() throws {
        let t = try URITemplate("{a}")
        let m = try t.match("zzz")
        // "zzz" matches {a} as the string "zzz"; use a template with a literal.
        let t2 = try URITemplate("x{a}")
        let m2 = try t2.match("yzzz")
        XCTAssertNil(m2)
        _ = m
    }

    func testNonMatchingLiteralReturnsNil() throws {
        let t = try URITemplate("x{a}")
        let m = try t.match("yzzz")
        XCTAssertNil(m)
    }

    // MARK: - Ambiguity errors

    func testAmbiguousAdjacentDefault() {
        let t = try! URITemplate("{a}{b}")
        XCTAssertThrowsError(try t.match("xy")) { err in
            guard case MatchError.ambiguousTemplate = err else { return XCTFail("wrong error \(err)") }
        }
    }

    func testAmbiguousAdjacentPlus() {
        let t = try! URITemplate("{a}{+b}")
        XCTAssertThrowsError(try t.match("x+y")) { err in
            guard case MatchError.ambiguousTemplate = err else { return XCTFail("wrong error \(err)") }
        }
    }

    func testAmbiguousAdjacentHash() {
        let t = try! URITemplate("{a}{#b}")
        XCTAssertThrowsError(try t.match("x#y")) { err in
            guard case MatchError.ambiguousTemplate = err else { return XCTFail("wrong error \(err)") }
        }
    }

    func testAmbiguousAdjacentSemicolon() {
        let t = try! URITemplate("{a}{;b}")
        XCTAssertThrowsError(try t.match("x;b=y")) { err in
            guard case MatchError.ambiguousTemplate = err else { return XCTFail("wrong error \(err)") }
        }
    }

    func testAmbiguousAdjacentQuestion() {
        let t = try! URITemplate("{a}{?b}")
        XCTAssertThrowsError(try t.match("x?b=y")) { err in
            guard case MatchError.ambiguousTemplate = err else { return XCTFail("wrong error \(err)") }
        }
    }

    func testAmbiguousAdjacentAmpersand() {
        let t = try! URITemplate("{a}{&b}")
        XCTAssertThrowsError(try t.match("x&b=y")) { err in
            guard case MatchError.ambiguousTemplate = err else { return XCTFail("wrong error \(err)") }
        }
    }

    // A delimiter that is unreserved is a safe boundary even after a
    // reserved-keeping operator.
    func testSafeDelimiterAfterPlus() throws {
        let t = try URITemplate("{+a}{.b}")
        let uri = try t.expand(with: ["a": "x", "b": "y"])
        XCTAssertEqual(uri, "x.y")
        let m = try t.match(uri)
        XCTAssertEqual(m?["a"], .string("x"))
        XCTAssertEqual(m?["b"], .string("y"))
    }

    // MARK: - 1,000 seeded round-trips

    func testSeededRoundTrip() throws {
        var rng = SeededRNG(seed: 0xC0FFEE)
        let ops: [URITemplate.Operator?] = [nil, .plus, .hash, .dot, .slash, .semicolon, .question, .ampersand]

        for _ in 0..<1000 {
            // Build a random template: 1-3 expressions separated by literals.
            // Values use lowercase letters and literals use uppercase letters,
            // so a literal can never appear inside a value and every boundary
            // is unambiguous.
            var template = ""
            var values: [String: URITemplate.Value] = [:]
            let nExpr = 1 + rng.below(3)
            for i in 0..<nExpr {
                if i > 0 {
                    let upper = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
                    let ln = 1 + rng.below(3)
                    template += (0..<ln).map { _ in String(upper[rng.below(upper.count)]) }.joined()
                }
                let op = ops[rng.below(ops.count)]
                let opStr = op.map { String($0.rawValue) } ?? ""
                // A single varspec per expression keeps the piece count equal
                // to the varspec count, so composite values stay unambiguous.
                let vn = 1 + rng.below(4)
                let name = (0..<vn).map { _ in String(varnameChars[rng.below(varnameChars.count)]) }.joined()
                template += "{\(opStr)\(name)}"
                values[name] = makeValue(&rng, op: op)
            }

            let t = try URITemplate(template)
            let uri = try t.expand(with: values)
            let m = try t.match(uri)
            XCTAssertNotNil(m, "match returned nil for \(template) -> \(uri)")
            guard let m = m else { continue }

            for (name, value) in values {
                let got = m[name]
                XCTAssertEqual(got, value, "mismatch for \(name) in \(template) -> \(uri)")
            }
        }
    }
}
