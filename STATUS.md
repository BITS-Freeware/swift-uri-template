# Status

- **Current milestone:** M6 (Matching) — done, CI green.
- **Last done:** M6: `template.match(_ uri:)` recovers variables from a URI.
  Engine walks the template left to right; expressions are bounded by a
  literal, the URI end, or a safe delimiter (only a following `.` operator,
  since it is the only unreserved prefix). Adjacent expressions without a safe
  delimiter throw `MatchError.ambiguousTemplate`. Recovers list/assoc values
  (exploded and non-exploded). 63 tests pass, incl. a 1,000-case seeded
  round-trip. Documented in docs/MATCHING.md; decision
  docs/decisions/0004-matching-safe-delimiter.md.
- **Next step:** M7 — Foundation helpers (URL/URLComponents, values from
  `[String: String]` and `Encodable`) + benchmark (100k expansions, time in
  docs/PERF.md, quick mode in scripts/check.sh).
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Notes

- Suite case shapes: positive `[template, result-or-[results]]`; negative
  `[template, false]` (must fail to parse or expand).
- Harness gates tighten per milestone: M3 asserts levels 1-2 pass, M4 the
  spec examples, M5 extended + negative.
- `expand` throws `ExpansionError.prefixOnComposite` when a prefix modifier
  is applied to a list or assoc value. Decision: docs/decisions/0001-parser-strictness.md.

## Log

- 2026-12-01: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-01: M0 skeleton: package, check.sh, CI, vendored suite (270 cases), harness. 2 tests.
- 2026-12-01: M1 parser + per-rule unit tests; 25 tests pass, 36/36 negative cases fail.
- 2026-12-01: untracked .build/ (was committed in M0) + .gitignore; CI green on main.
- 2026-12-01: M2 Value kinds + undefined/empty distinction + literal conformances; 35 tests pass.
- 2026-12-01: M3 levels 1-2 expansion (simple/reserved/fragment + encoding); 36 tests pass.
- 2026-12-01: M4 levels 3-4 expansion (named operators, multi-var, prefix, explode); 37 tests pass, all 32 spec-example cases pass.
- 2026-12-01: M5 extended + negative cases pass (53 + 36); ordered JSON parser in harness; 39 tests pass.
- 2026-12-02: M6 matching: `match(_ uri:)` + `MatchError.ambiguousTemplate`; safe-delimiter rule (only `.`); list/assoc recovery; 63 tests pass incl. 1,000-case seeded round-trip; docs/MATCHING.md + decision 0004.
