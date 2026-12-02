# Changelog

All notable changes to this project are recorded here.

## 0.1.0 — 2026-12-02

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
