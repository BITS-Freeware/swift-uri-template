# Status

- **Current milestone:** none open. M0 to M8 are done, and 0.1.0 is released.
- **Last done:** a full review against RFC 6570 for 0.2.0 (see Unreleased in
  `CHANGELOG.md`), with expansion compared with a second implementation of the
  RFC's algorithm on 160,000 random templates.
- **Next step:** release 0.2.0.
- **Blocked on:** nothing.

## Needs the Maintainer

- Release 0.2.0: approve the version, then tag the commit on `main`.
- Breaking changes left for a decision: renaming the generic public types
  `Value`, `Expression` (also a Foundation type), and `Operator`; and moving to
  Swift 6 language mode.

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
