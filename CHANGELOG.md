# Changelog

All notable changes to this project are recorded here.

## [Unreleased]

## [0.2.0] - 2026-12-23

### Fixed

- An exploded associative array writes `name=` for a pair with an empty
  value (`{keys*}` gives `a=,b=1`), as RFC 6570 section 3.2.1 says. Only `;`
  leaves out the `=`.
- `{+var:n}` and `{#var:n}` no longer cut a percent-encoded triplet in the
  value: `{+v:2}` on `a%20b` gives `a%20`, not `a%25`. Triplets that encode one
  code point count as one character.
- A combining mark after a brace, a quote, or a digit no longer hides it. The
  template `{a}` followed by U+0301 was reported as unterminated.
- A `TemplateError` in a variable list carries the whole template; it carried
  only the part at fault, which `position` did not refer to. Positions count
  Unicode code points.
- `URITemplate.Value.values(from:)` keeps every digit of integers and `Decimal`s, sorts
  the pairs of associative arrays (their order changed from run to run), and
  accepts strings that start with a combining mark.
- `match` only accepts text an expression could have produced and backtracks
  over repeated literals, so every binding re-expands to the matched URI.
  `{+a}/{b}` on `x/y/z` now gives `a = "x/y"`, `b = "z"`; `{a}` and `{a*}`
  no longer match text containing a raw `/`. `matchStrict` returns `nil`
  for URIs that only matched with non-round-tripping bindings; `match` still
  accepts loosely encoded ones (see Added).
- Strict matching verifies every candidate by re-expanding it, so the
  round-trip guarantee holds (up to percent-encoding hex case). Strict
  matching no longer accepts wrong names in `;`/`?`/`&` expressions, values
  longer than a prefix modifier, invalid UTF-8, `{.a}`/`{/a}` text it would split wrongly, or
  undecoded exploded assoc values; `{+a}` keeps triplets such as `%2F` that
  decoding would not reproduce; `{a,b}` no longer binds empty strings.
- `match` work is linear in the URI length (lookup tables plus a work
  budget); `{+a}/{+b}/{+c}!` on 100,000 slashes went from minutes to
  milliseconds.
- Multi-varspec expressions with fewer values than varspecs (`{?x,y}` on
  `?x=1`) bind the missing variables as undefined instead of throwing
  `ambiguousTemplate`. Templates with inseparable adjacent expressions
  throw `ambiguousTemplate` before looking at the URI (previously some
  returned `nil` when an earlier literal did not match).
- The internal JSON reader rejects `\u` escapes with a sign (`\u+041`).
- The prefix modifier counts Unicode code points, not grapheme clusters.
- Percent-encoding uses a lookup table instead of per-byte `String(format:)`.
- The internal JSON reader (used by `URITemplate.Value.values(from:)`) limits nesting to
  256 levels and rejects lone surrogate escapes instead of trapping.
  `URITemplate.Value.values(from:)` throws the new `ValueError.nestingTooDeep` (a new
  case: exhaustive `switch` statements over `ValueError` need updating).
- `ExpansionError.prefixOnUndefined` is documented as never thrown.
- README states the Swift 5.10 minimum.

### Added

- `URITemplate.variableNames`, the variables of a template in order.
- `URITemplate.Value.values(from:)` accepts numbers and booleans inside lists and objects,
  and leaves out `null`, which it used to refuse.
- `URITemplate`, `ParsedTemplate`, `URITemplate.Value`, and the types they hold are
  `Hashable`, and a `URITemplate` prints as its template.
- `matchStrict(_:)` returns only bindings that re-expand to the URI.
  `match(_:)` tries that first and, when it finds nothing, still accepts
  loosely encoded URIs as before (unencoded `+`, `:` or `/` in a query
  value, `%41`, raw non-ASCII), so existing callers keep matching them.

### Changed

- **Three public types have moved into `URITemplate`**: use
  `URITemplate.Value`, `URITemplate.Operator`, and `URITemplate.Expression`,
  which clashed with Foundation's `Expression`. The old names `Value` and
  `Operator` still work, with a warning.
- Public API types are now `Sendable`.
- `JSONValue`, `JSONError` and `OrderedJSONParser` are no longer public (they
  were test-support types that collided with other libraries' names). No
  library API used them. Source-incompatible only for callers that imported
  them.

## [0.1.0] - 2026-12-02

First release. A dependency-free Swift library for URI Templates (RFC 6570,
all four levels) that parses, expands, and matches a URI back to its
variables.

### Added

- **Parser** — a strict RFC 6570 section 2 parser for template strings, with
  per-rule error reporting (`TemplateError`).
- **Values** — `Value` as a string, a list of strings, or an associative array
  of string pairs; the undefined/empty distinction; literal conformances.
- **Expansion** — all four levels: simple, reserved, fragment (level 1–2) and
  the named operators, multi-variable, prefix and explode modifiers
  (level 3–4), with percent-encoding.
- **Conformance** — held to the public uritemplate-test suite, including the
  extended and negative cases.
- **Matching** — `template.match(_ uri:)` recovers the variable values from a
  URI, including list and associative values; `MatchError.ambiguousTemplate`
  for templates that cannot be disambiguated.
- **Foundation helpers** — `expandURL` and `expandComponents`;
  `Value.values(from:)` for `Encodable` types (key order preserved); and
  `expand(with: [String: String])` for plain-string values.
- **Benchmark** — a `URITemplateBenchmark` executable; 100,000 expansions of a
  level 4 template recorded in `docs/PERF.md`, with a quick mode in
  `scripts/check.sh`.
- **Documentation** — README API guide, `docs/MATCHING.md`, and decision
  records in `docs/decisions/`.
