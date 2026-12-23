# 0008: Code points in templates, prefixes, and `Encodable` values

## Context

A review for 0.2.0 compared the library with RFC 6570 section 3.2.1 step by
step, and found three places where a convenient shortcut gave wrong results:

- The parser walked Swift `Character`s. A combining mark after `}` makes one
  `Character` of both, so the brace was not seen.
- `{+var:n}` cut the value by code points. The section asks to take care "not
  to split multi-octet or pct-encoded triplet characters that represent a
  single Unicode code point". Reserved expansion copies triplets from the
  value, so a cut inside one turned `%20` into `%25`.
- `Value.values(from:)` promised the order of an object's keys. `JSONEncoder`
  has no such order, so the same call gave different URIs on different runs.

## Decision

- The parser walks Unicode scalars, and error positions count them.
- With `+` and `#`, triplets in a value that together encode one code point
  count as one character for a prefix, and are kept whole. A triplet that is
  not part of valid UTF-8 counts as one character too. With the other
  operators `%` is an ordinary character, because it is encoded as `%25`.
- `Value.values(from:)` sorts pairs by the UTF-8 bytes of their names. Sorting
  does not depend on the platform's `JSONEncoder`. Numbers keep the digits the
  encoder wrote, except that a 17-digit `Double` is shortened to the text that
  reads back the same.
- `null` is undefined (section 2.3), so it is left out at every level.

## Consequences

- Error positions differ from 0.1.0 when a template has characters made of
  several code points before the error.
- Some other implementations count each character of a triplet in `{+var:n}`.
  The public test suite does not cover this case.
