import Foundation
import XCTest
@testable import URITemplate

/// Seeded mutation fuzzing over the vendored uritemplate-test corpus. Any
/// trap fails the run; every match that is returned must round-trip. The
/// suite runs a few hundred cases; set URITEMPLATE_FUZZ_CASES (and optionally
/// URITEMPLATE_FUZZ_SEED) for a longer run.
final class FuzzTests: XCTestCase {
    typealias PRNG = MatchPropertyTests.PRNG

    static let oddInserts = ["{", "}", "{{{{{{{{", "%", "%2", "%ZZ", "%ED%A0%80", "%FF%FE", ":", ":0",
                             ":99999999999999999999", "*", ",", "{+", "{?", "=", "\u{663}", "\u{FEFF}",
                             "\u{301}", "\u{1F600}", "\u{FFFD}", "\r\n", "\0", " ", "'", "!", "|", "@"]

    static func mutate(_ s: String, _ r: inout PRNG) -> String {
        var b = Array(s.utf8)
        for _ in 0..<(1 + r.below(3)) {
            switch r.below(6) {
            case 0 where !b.isEmpty:  // flip a bit
                let i = r.below(b.count)
                b[i] ^= UInt8(1 << r.below(8))
            case 1 where !b.isEmpty:  // truncate
                b.removeLast(r.below(b.count))
            case 2 where !b.isEmpty:  // duplicate a slice
                let i = r.below(b.count)
                let j = min(b.count, i + 1 + r.below(16))
                let copies = r.below(4) == 0 ? 200 : 2
                b.replaceSubrange(i..<j, with: Array(repeating: Array(b[i..<j]), count: copies).joined())
            case 3:                   // insert something odd
                let i = r.below(b.count + 1)
                b.insert(contentsOf: Array(r.pick(oddInserts).utf8), at: i)
            case 4 where !b.isEmpty:  // delete a byte
                b.remove(at: r.below(b.count))
            default:                  // splice a random ASCII byte
                b.insert(UInt8(0x20 + r.below(0x5F)), at: r.below(b.count + 1))
            }
        }
        return String(decoding: b, as: UTF8.self)
    }

    static func corpus() throws -> [ConformanceCase] {
        try SuiteLoader.suites.flatMap { try SuiteLoader.load($0.name) }
    }

    func runFuzz(cases: Int, seed: UInt64) throws {
        let corpus = try Self.corpus()
        var r = PRNG(state: seed)
        for _ in 0..<cases {
            let c = r.pick(corpus)
            let values = c.variables.mapValues { URITemplate.Value.from($0) }
            let tpl = r.below(4) == 0 ? c.template : Self.mutate(c.template, &r)
            guard let t = try? URITemplate(tpl) else { continue }
            var uris = [c.expected.first ?? "", Self.mutate(c.expected.first ?? tpl, &r)]
            if let expanded = try? t.expand(with: values) {
                uris.append(expanded)
                uris.append(Self.mutate(expanded, &r))
            }
            for uri in uris {
                MatchRoundTripTests.assertRoundTripOrNil(t, uri)
            }
        }
    }

    func testFuzzMatchAndExpand() throws {
        let env = ProcessInfo.processInfo.environment
        let cases = env["URITEMPLATE_FUZZ_CASES"].flatMap { Int($0) } ?? 300
        let seed = env["URITEMPLATE_FUZZ_SEED"].flatMap { UInt64($0) } ?? 0xF022
        try runFuzz(cases: cases, seed: seed)
    }

    func testFuzzJSONHelper() throws {
        var r = PRNG(state: 0x15_0A)
        let seeds = ["{\"a\": [\"x\", \"y\"], \"b\": {\"k\": \"v\"}, \"n\": -1.5e3}", "\"\\ud83d\\ude00\"",
                     "[[[[[[[[[[1]]]]]]]]]]", "{\"\\u00e9\": 1e400, \"z\": 123456789012345678901234567890}"]
        for _ in 0..<500 {
            var parser = OrderedJSONParser(Self.mutate(r.pick(seeds), &r))
            _ = try? parser.parse()
        }
    }
}
