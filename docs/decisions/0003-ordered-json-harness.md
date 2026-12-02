# 0003 — Ordered JSON parsing for the conformance harness

## Context

The vendored uritemplate-test suite stores associative-array variables as
JSON objects. The expected expansion results for those cases depend on the
order the keys appear in the file (the reference implementations preserve
insertion order, and the suite lists multiple acceptable orderings only
where the order is genuinely unspecified).

`JSONSerialization` decodes objects into `NSDictionary`, which does not
preserve key order. When the harness used it, the three associative-array
cases in `extended-tests.json` (the `{+keys}`, `{#keys}` and `{keys}`
reserved-expansion cases) failed: the library expanded the pairs in a
different order than the file's first listed expected result.

## Decision

The harness parses the suite files with a small, self-contained
recursive-descent JSON parser (`OrderedJSONParser`) that keeps object keys
in file order. The harness's `Variable.assoc` case stores pairs as an
ordered array of `(String, String)` rather than a Swift dictionary, so the
file order survives all the way to expansion.

The parser lives in the test target, not the library: it exists only to
load the conformance data and is not part of the public API.

## Consequences

- The three previously-failing extended cases pass with the file's key
  order, matching the reference implementations.
- The harness no longer depends on `JSONSerialization` for the suite files.
- The parser is a dependency-free ~180-line file in the test target; it
  handles the full JSON grammar (objects, arrays, strings with escapes,
  numbers, booleans, null) and throws `JSONError` on malformed input.
- If the suite is ever updated from upstream, the parser needs no change
  (it is format-agnostic).
