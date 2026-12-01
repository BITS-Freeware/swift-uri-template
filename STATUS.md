# Status

- **Current milestone:** M1 (parser)
- **Last done:** M0: skeleton + CI. Package `URITemplate`, `scripts/check.sh`
  (swift build + swift test), CI on ubuntu/macos, vendored uritemplate-test
  suite (commit 4171dac, 270 cases: 64+117+53+36) with SOURCE.md, harness
  loads all four suites and lists every case.
- **Next step:** M1 — parser: literals + expressions, operators, variable
  lists, `:N` prefix, `*` explode, percent-encoded names; errors with char
  position. Negative cases must fail to parse.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Notes

- Suite case shapes: positive `[template, result-or-[results]]`; negative
  `[template, false]` (must fail to parse or expand).
- Harness gates tighten per milestone: M3 asserts levels 1-2 pass, M4 the
  spec examples, M5 extended + negative.

## Log

- 2026-12-01: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-01: M0 skeleton: package, check.sh, CI, vendored suite (270 cases), harness. 2 tests.
