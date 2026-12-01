# Status

- **Current milestone:** M1 (parser) — done, CI green.
- **Last done:** M1 parser: strict RFC 6570 section 2 ABNF. Operators
  `+ # . / ; ? &`, reserved `= , ! @ |` rejected, variable lists, `:N`
  prefix (1..9999, no leading zero), `*` explode, percent-encoded names;
  errors carry the 0-based char position. Per-rule unit tests (ParserTests,
  22 tests) + vendored harness (3 tests). All 25 pass.
- **Next step:** M2 — `URITemplate.Value`: string / list / associative
  array (keeps pair order), literal conformances, undefined distinct from
  empty. Unit tests cover each kind incl. empty list + empty assoc array.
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
