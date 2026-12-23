import XCTest
@testable import URITemplate

/// Seeded property checks: random templates and values (reserved
/// characters, `%`, non-ASCII, combining marks, empty values) are expanded,
/// and matching the result must give bindings that re-expand to it.
final class MatchPropertyTests: XCTestCase {

    /// SplitMix64, so runs are reproducible on every platform.
    struct PRNG {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
        mutating func pick<T>(_ a: [T]) -> T { a[below(a.count)] }
    }

    static let atoms = ["a", "b", "z9", "-", ".", "_", "~", "/", ",", "=", "&", ";", "?", "#", "+",
                        "%", "%41", "%2F", " ", "\u{E9}", "e\u{301}", "\u{1F600}", "\u{FEFF}", "\u{663}", ":"]
    static let names = ["a", "b", "c", "x_1"]
    static let ops = ["", "+", "#", ".", "/", ";", "?", "&"]
    static let literals = ["/", "-", "x", "?q=", "&", "%20", "\u{E9}", "/v1/", ".", "~"]

    static func word(_ r: inout PRNG, atoms: [String] = atoms) -> String {
        (0..<r.below(4)).map { _ in r.pick(atoms) }.joined()
    }

    static func value(_ r: inout PRNG, forPrefix: Bool, atoms: [String] = atoms) -> URITemplate.Value {
        switch forPrefix ? 0 : r.below(5) {
        case 0, 1: return .string(word(&r, atoms: atoms))
        case 2: return .list((0..<r.below(4)).map { _ in word(&r, atoms: atoms) })
        case 3:
            return .assoc((0..<r.below(4)).map { _ in
                AssocEntry(name: word(&r, atoms: atoms), value: word(&r, atoms: atoms))
            })
        default: return .undefined
        }
    }

    /// Returns a random template and values for it.
    static func randomCase(_ r: inout PRNG, singleSpec: Bool = false) -> (String, [String: URITemplate.Value]) {
        var tpl = ""
        var values: [String: URITemplate.Value] = [:]
        var prefixed = Set<String>()
        let nParts = 1 + r.below(3)
        for i in 0..<nParts {
            var op = r.pick(ops)
            if i > 0 {
                if r.below(4) == 0 { op = "." } else { tpl += r.pick(literals) }
            }
            var specs: [String] = []
            for _ in 0..<(singleSpec ? 1 : 1 + r.below(3)) {
                let name = singleSpec ? names[i] : r.pick(names)
                var spec = name
                switch r.below(4) {
                case 0: spec += "*"
                case 1: spec += ":\(1 + r.below(4))"; prefixed.insert(name)
                default: break
                }
                specs.append(spec)
            }
            tpl += "{" + op + specs.joined(separator: ",") + "}"
        }
        if r.below(3) == 0 { tpl += r.pick(literals) }
        let valueAtoms = singleSpec ? atoms.filter { $0 != "." } : atoms
        for n in names { values[n] = value(&r, forPrefix: prefixed.contains(n), atoms: valueAtoms) }
        return (tpl, values)
    }

    func testSeededExpandThenMatchRoundTrips() throws {
        var r = PRNG(state: 0x5EED_0001)
        var matched = 0, total = 0
        for _ in 0..<1500 {
            let (tpl, values) = Self.randomCase(&r)
            let t = try URITemplate(tpl)
            let uri = try t.expand(with: values)
            // RFC 6570 invariant: output is ASCII, with `%` only in triplets.
            XCTAssertTrue(uri.utf8.allSatisfy { $0 < 0x80 && $0 > 0x20 }, "\(tpl) -> \(uri)")
            total += 1
            guard let m = try? t.matchStrict(uri) else { continue }
            matched += 1
            XCTAssertEqual(try t.expand(with: m), uri, "\(tpl) -> \(uri) bound \(m)")
        }
        print("property: \(matched)/\(total) expansions matched")
        XCTAssertGreaterThan(matched, total * 3 / 4)
    }

    /// With one varspec per expression, distinct names and a literal or `.`
    /// between expressions, every expansion must match. (Values here have no
    /// `.`: inside an exploded `{.a*}` an unreserved `.` cannot be told from
    /// the item separator, so such values may read back differently.)
    func testSeededSingleVarspecExpansionsAlwaysMatch() throws {
        var r = PRNG(state: 0x5EED_0002)
        for _ in 0..<1000 {
            let (tpl, values) = Self.randomCase(&r, singleSpec: true)
            let t = try URITemplate(tpl)
            let uri = try t.expand(with: values)
            let m = try t.match(uri)
            XCTAssertNotNil(m, "\(tpl) -> \(uri) from \(values)")
            if let m = m { XCTAssertEqual(try t.expand(with: m), uri, "\(tpl) -> \(uri) bound \(m)") }
        }
    }
}
