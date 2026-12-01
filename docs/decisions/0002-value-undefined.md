# 0002 — Value kinds and the undefined / empty distinction

## Context

M2 defines `URITemplate.Value`: a string, a list of strings, or an
associative array of strings (pair order kept). RFC 6570 section 2.3 also
requires an *undefined* value, and the expansion rules treat an empty list
or an empty associative array the same as an undefined variable (they
produce no output). The type must therefore distinguish "undefined" from
"an empty but present collection", while exposing a single predicate for
the expansion-time behavior.

## Decision

- `Value` is an enum: `.string(String)`, `.list([String])`,
  `.assoc([AssocEntry])`, `.undefined`.
- `AssocEntry` is a named struct (`name`, `value`) so `Value` can synthesize
  `Equatable` and so pair order is preserved (a `[String: String]` would
  not keep order).
- `isUndefined` is `true` for `.undefined`, `.list([])` and `.assoc([])` —
  the three values that produce no output during expansion. An empty string
  (`.string("")`) is a *defined* value and does not count.
- `isComposite` is `true` only for `.list` and `.assoc` (used by the
  prefix-on-composite expansion guard).
- `Value` conforms to `ExpressibleByStringLiteral`,
  `ExpressibleByArrayLiteral` and `ExpressibleByDictionaryLiteral`, so test
  and client code can write `let v: Value = "a"`, `["a", "b"]` and
  `["k": "v"]`. The dictionary literal's variadic elements keep source
  order, so `["b": "2", "a": "1"]` yields `b` then `a`.

## Consequences

- **Name collision (gotcha).** Once `Value` conforms to
  `ExpressibleByDictionaryLiteral`, the protocol's associated type is also
  named `Value`, so inside `extension Value` the bare name `Value` resolves
  to that associated type (`String`), not the enum. A return type written
  as `-> Value` inside such an extension fails to compile. Use `-> Self`
  (or reference the enum from outside the extension). This bit the harness
  test's `Value.from(_:)`; fixed to return `Self`.
- The three "no output" cases are still three distinct values, so
  `XCTAssertNotEqual(Value.list([]), .undefined)` holds — the distinction
  the roadmap requires is preserved, and `isUndefined` is the only place
  they are unified.
