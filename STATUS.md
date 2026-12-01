# Status

- **Current milestone:** M3 (Levels 1 and 2) — done, CI green.
- **Last done:** M3 expansion: simple string, reserved (`+`), fragment
  (`#`); unreserved + reserved char sets; existing percent-encoded triplets
  kept as-is in reserved/fragment expansion. Literal parts percent-encoded
  (non-ASCII, e.g. `café` → `caf%C3%A9`). 10 level 1-2 conformance cases
  pass (spec-examples + extended-tests). 36 tests pass.
- **Next step:** M4 — levels 3 and 4: `.`, `/`, `;`, `?`, `&` operators,
  multiple variables per expression, prefix values, explode, for lists and
  associative arrays.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Notes

- Suite case shapes: positive `[template, result-or-[results]]`; negative
  `[template, false]` (must fail to parse or expand).
- Harness gates tighten per milestone: M3 asserts levels 1-2 pass, M4 the
  spec examples, M5 extended + negative.
- M3 `expand` throws `ExpansionError` for level 3+ features (named
  operators, multiple values, prefix, explode, composite values). Decision:
  docs/decisions/0001-parser-strictness.md.

## Log

- 2026-12-01: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-01: M0 skeleton: package, check.sh, CI, vendored suite (270 cases), harness. 2 tests.
- 2026-12-01: M1 parser + per-rule unit tests; 25 tests pass, 36/36 negative cases fail.
- 2026-12-01: untracked .build/ (was committed in M0) + .gitignore; CI green on main.
- 2026-12-01: M2 Value kinds + undefined/empty distinction + literal conformances; 35 tests pass.
- 2026-12-01: M3 levels 1-2 expansion (simple/reserved/fragment + encoding); 36 tests pass.
