# Status

- **Current milestone:** M7 (Foundation helpers and performance) — done, CI green.
- **Last done:** M7: `URL`/`URLComponents` helpers (`expandURL`,
  `expandComponents`), `Value.values(from:)` for `Encodable` (JSONEncoder +
  ordered JSON parse, so assoc order is kept) and `expand(with: [String:
  String])`. `OrderedJSONParser` moved from the test target to the main
  target. Benchmark target `URITemplateBenchmark` (100k expansions of a
  level 4 template); 100k in 643 ms (~6.4 µs/expansion, debug build) recorded
  in docs/PERF.md; quick mode (1,000 iters) runs in scripts/check.sh. 71
  tests pass. Decision docs/decisions/0005-encodable-helper.md.
- **Next step:** M8 — README API guide (examples verified against the real
  API), CHANGELOG.md, tag v0.1.0.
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
- 2026-12-02: M7 Foundation helpers + benchmark: `expandURL`/`expandComponents`, `Value.values(from:)` (Encodable, ordered JSON), `expand(with: [String: String])`; OrderedJSONParser moved to main target; `URITemplateBenchmark` (100k level-4 expansions, 643 ms debug) + docs/PERF.md + quick mode in check.sh; 71 tests pass; decision 0005.
