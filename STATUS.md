# Status

- **Current milestone:** M4 (Levels 3 and 4) — done, CI green.
- **Last done:** M4 expansion: `.`, `/`, `;`, `?`, `&` operators, multiple
  variables per expression, prefix values (`:N`), explode (`*`) for lists and
  associative arrays. Assoc explode renders `name=value` pairs; `;` drops `=`
  for empty values, `?`/`&` keep it. All 32 cases in spec-examples.json and
  spec-examples-by-section.json pass (10 level 1-2, 22 level 3-4). 37 tests pass.
- **Next step:** M5 — extended-tests.json and negative-tests.json pass;
  record pass counts here.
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
