# Roadmap

Goal: `swift-uri-template` 0.1.0, a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, Linux) that parses and expands URI Templates at all four levels of RFC 6570, and matches a URI back to its variables where the template allows it.

Fixed choices: Swift Package Manager only; one library product, `URITemplate`; no dependencies outside the Swift standard library and Foundation; MIT license; `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories).

Oracles:
- The `uritemplate-test` suite (github.com/uri-templates/uritemplate-test: `spec-examples.json`, `spec-examples-by-section.json`, `extended-tests.json` and `negative-tests.json`), vendored under `Tests/Conformance/uritemplate-test/` with a `SOURCE.md` naming the upstream commit and license. A case can list several acceptable results (associative arrays have no fixed order); a result passes if it matches any of them.
- Every example in RFC 6570, written into tests with the section number in each test name.

## M0: Skeleton and CI
Package `URITemplate`, `scripts/check.sh` (swift build, swift test), `.github/workflows/ci.yml` on `ubuntu-latest` and `macos-latest`, and the vendored suite with its `SOURCE.md`. A test harness that loads each suite file and runs its cases (all expected to fail for now are listed, not skipped silently).
Done when: `scripts/check.sh` passes locally and on CI.

## M1: Parser
Parse a template into literals and expressions: the operators `+ # . / ; ? &`, the reserved operators `= , ! @ |` rejected, variable lists, the prefix modifier `:N` (1 to 9999) and the explode modifier `*`, and percent-encoded triplets in variable names. Errors carry the character position.
Done when: every template in `negative-tests.json` fails to parse or expand as the suite expects, and unit tests cover each grammar rule in RFC 6570 section 2.

## M2: Values
`URITemplate.Value`: a string, a list, or an associative array that keeps its pair order. Literal conformances (`ExpressibleByStringLiteral`, `ExpressibleByArrayLiteral`, `ExpressibleByDictionaryLiteral`) and an undefined value distinct from an empty one.
Done when: unit tests cover each kind, including empty list and empty associative array (both undefined under RFC 6570 section 2.3).

## M3: Levels 1 and 2
Simple string expansion, reserved expansion (`+`) and fragment expansion (`#`), with the unreserved and reserved character sets and existing percent-encoded triplets kept as they are in reserved expansion.
Done when: every level 1 and level 2 case in `spec-examples.json` passes.

## M4: Levels 3 and 4
The `.`, `/`, `;`, `?` and `&` operators, multiple variables per expression, prefix values and explode, for lists and associative arrays.
Done when: every case in `spec-examples.json` and `spec-examples-by-section.json` passes.

## M5: Extended cases
Done when: every case in `extended-tests.json` and `negative-tests.json` passes. Record the pass counts in `STATUS.md`.

## M6: Matching
`template.match(_ uri: String) -> [String: Value]?` returns the variables that expand to the given URI. It supports templates where each expression is separated by literal text or by its own operator's delimiter; for others it throws a clear "ambiguous template" error at match time. Document which templates match in `docs/MATCHING.md`.
Done when: for 1,000 seeded random templates and values within the supported set, `match(expand(values))` gives back the values (strings compare after decoding), and unit tests cover each operator and each ambiguity error.

## M7: Foundation helpers and performance
`URL` and `URLComponents` helpers, building values from `[String: String]` and `Encodable` types, and a benchmark (100,000 expansions of a level 4 template; record the time in `docs/PERF.md` and run a quick mode in `scripts/check.sh`).
Done when: tests cover the helpers and the benchmark runs in `scripts/check.sh`.

## M8: Documentation and 0.1.0
README API guide with examples verified against the real API, `CHANGELOG.md`, and tag `v0.1.0`.
Done when: the tag is pushed with CI green. Then list "Move to BITS-Freeware" under Needs the Maintainer.
