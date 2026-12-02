# Status

- **Current milestone:** M5 (Extended cases) — done, CI green.
- **Last done:** M5: all 53 extended-tests.json and all 36 negative-tests.json
  cases pass. Harness now parses the suite files with a small ordered JSON
  parser (JSONSerialization loses object key order, which the suite's
  associative-array expected results depend on); `Variable.assoc` keeps
  pairs in file order. 39 tests pass.
- **Next step:** M6 — matching: parse a URI back to its variables.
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
