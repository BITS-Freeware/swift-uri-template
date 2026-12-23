# 0005: Encodable helper uses JSONEncoder + ordered JSON

## Context

M7 requires building `Value`s from `Encodable` types. The natural approach is
to encode the value to JSON and map each top-level key to a `Value`. Two
constraints:

1. `Value.assoc` preserves pair order (RFC 6570 associative arrays are
   ordered). Foundation's `JSONSerialization` and `JSONEncoder` do not
   guarantee dictionary key order, so a plain `JSONEncoder` → `[String: Any]`
   round-trip would lose assoc ordering.
2. The package is dependency-free.

## Decision

Encode with `JSONEncoder` to get a JSON string, then parse that string with
the package's own `OrderedJSONParser` (moved from the test target into the
main target in M7). The parser preserves object key order, so assoc values
keep their encoded order.

- `Value.values(from:)` encodes the `Encodable` value, parses the JSON, and
  maps each top-level key: a JSON string/number/bool becomes a string value,
  an array of strings becomes a list, an object of strings becomes an assoc.
  Anything else (nested composite, number inside a list, `null`) throws
  `ValueError.notRepresentable(key)`; a non-object top level throws
  `ValueError.notAnObject`.
- Whole JSON numbers are formatted without a trailing `.0` (`3`, not `3.0`).

Because `JSONEncoder` does not guarantee key order, tests that assert assoc
contents compare order-insensitively.

## Amended by 0008

Pairs are sorted by name. Numbers and booleans are accepted inside lists and
objects, and `null` is left out. See decision 0008.

## Consequences

- `OrderedJSONParser`/`JSONValue`/`JSONError` are now part of the public
  target (the conformance harness imports them from `URITemplate`). This is
  fine: they are small, dependency-free, and the harness already depended on
  them.
- The `Encodable` helper is lossy by design: it only accepts the value shapes
  a URI template can express (strings, lists of strings, assoc of strings).
  Richer shapes throw a clear error rather than silently dropping data.
