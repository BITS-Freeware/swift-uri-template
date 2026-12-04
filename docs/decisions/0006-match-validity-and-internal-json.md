# 0006 — Match validity, code-point prefixes, internal JSON helper

## Context

An audit found that `match` could return bindings that do not re-expand to
the URI, that the prefix modifier counted grapheme clusters, and that the
ordered JSON helper was public and unbounded in depth.

## Decision

- An expression may only consume text its expansion could produce; the engine
  backtracks over repeated literals with failed-state memoization and a step
  budget (exceeding it reports no match).
- Prefix lengths count Unicode scalars (RFC 6570 section 2.4.1 characters).
- The JSON helper is internal (only `Value.values(from:)` uses it), with a
  256-level depth limit surfaced as `ValueError.nestingTooDeep`.

## Consequences

- Matches are trustworthy; some previously accepted non-round-tripping URIs
  now return `nil`.
- A very adversarial template/URI pair can hit the step budget and report no
  match rather than take unbounded time.
