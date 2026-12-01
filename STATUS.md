# Status

- **Current milestone:** M2 (Values) — done, pending CI.
- **Last done:** M2 `Value`: `.string` / `.list` / `.assoc([AssocEntry])`
  (pair order kept) / `.undefined`; `isUndefined` true for undefined + empty
  list + empty assoc (RFC 6570 2.3), empty string is defined; literal
  conformances (string/array/dictionary). 10 ValueTests. 35 tests pass.
- **Next step:** M3 — levels 1 and 2 expansion: simple string, reserved
  (`+`), fragment (`#`); unreserved + reserved char sets; keep existing
  percent-encoded triplets as-is in reserved expansion.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Notes

- Suite case shapes: positive `[template, result-or-[results]]`; negative
  `[template, false]` (must fail to parse or expand).
- Harness gates tighten per milestone: M3 asserts levels 1-2 pass, M4 the
  spec examples, M5 extended + negative.
- M1 `expand` is a minimal guard only (prefix on composite throws); real
  expansion lands in M3/M4. Decision: docs/decisions/0001-parser-strictness.md.

## Log

- 2026-12-01: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-01: M0 skeleton: package, check.sh, CI, vendored suite (270 cases), harness. 2 tests.
- 2026-12-01: M1 parser + per-rule unit tests; 25 tests pass, 36/36 negative cases fail.
- 2026-12-01: untracked .build/ (was committed in M0) + .gitignore; CI green on main.
- 2026-12-01: M2 Value kinds + undefined/empty distinction + literal conformances; 35 tests pass.
