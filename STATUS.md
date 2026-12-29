# Status

- **Current milestone:** none open. M0 to M8 are done, and 0.2.0 is released.
- **Last done:** a full review against RFC 6570 for 0.2.0 (see 0.2.0 in
  `CHANGELOG.md`), with expansion compared with a second implementation of the
  RFC's algorithm on 160,000 random templates.
- **Next step:** none open.
- **Blocked on:** nothing.

## Needs the Maintainer

- Breaking change left for a decision: moving to Swift 6 language mode.

## Notes

- Suite case shapes: positive `[template, result-or-[results]]`; negative
  `[template, false]` (must fail to parse or expand).
- Harness gates tighten per milestone: M3 asserts levels 1-2 pass, M4 the
  spec examples, M5 extended + negative.
- `expand` throws `ExpansionError.prefixOnComposite` when a prefix modifier
  is applied to a list or assoc value. Decision: docs/decisions/0001-parser-strictness.md.

## Log

- 2026-12-23: review for 0.2.0: empty pairs, prefixes and triplets, a parser
  over code points, stable `Encodable` values, and CI with a pinned action (108
  tests). Older entries are in `docs/LOG.md`.
- 2026-12-23: `Value`, `Expression`, and `Operator` moved into `URITemplate`
  (decision 0009).
- 2026-12-23: version 0.2.0.
- 2026-12-24: releases come from a workflow once CI passes on `main`.
- 2026-12-25: the README lists the web pages to keep current with each release.
- 2026-12-29: the working guide says which cryptography may be added.
