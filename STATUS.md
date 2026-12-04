# Status

- **Current milestone:** M8 (Documentation and 0.1.0) — done. All milestones complete.
- **Last done:** M8: README API guide (install, expand via `Value` /
  `[String: String]` / `Encodable`, `URL`/`URLComponents` helpers, match,
  errors, conformance — every example verified against the real API),
  `CHANGELOG.md` (0.1.0), and tag `v0.1.0` pushed with CI green (run
  46858097738). 71 tests pass.
- **Next step:** none — swift-uri-template is done.
- **Blocked on:** nothing.

## Needs the Maintainer

- Breaking changes deferred (need a decision): renaming the generic public
  `Value` type; moving to Swift 6 language mode.
- Confirm the new Swift 5.10 CI job runs green on the first push.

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
- 2026-12-02: M8 docs + 0.1.0: README API guide (all examples verified against the real API), CHANGELOG.md, tag v0.1.0 pushed with CI green (run 46858097738). All milestones complete; "Move to BITS-Freeware" listed under Needs the Maintainer.
- 2026-12-04: audit fixes: match round-trip + backtracking, code-point prefix, table-based percent-encoding, JSON helper made internal with depth limit, Sendable, 5.10 CI job, hostile-input tests; decision 0006.
- 2026-12-04: verification pass: match verifies by re-expansion, linear work budget, by-section conformance asserted, property + fuzz tests; 95 tests pass; decision 0007.
