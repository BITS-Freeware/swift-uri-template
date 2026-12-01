# 0001 — Parser strictness and the two "prefix on composite" negatives

## Context

M1 requires every template in `negative-tests.json` to "fail to parse or expand
as the suite expects." The suite is stricter than the RFC in two ways, and the
RFC grammar (section 2) does not settle them:

1. **Variable names.** The RFC says `varname = varchar *( ["."] varchar )` with
   `varchar = ALPHA / DIGIT / "_" / pct-encoded`. This already excludes `-` and
   `~`, so `{~thing}` and `/{default-graph-uri}` are parse errors. The suite
   agrees. No ambiguity.

2. **Prefix on a composite value.** `{keys:1}` and `{+keys:1}` are *syntactically
   valid* — the prefix modifier `:N` is a legal `modifier-level4` and the parser
   cannot know whether `keys` is a composite value (the parser only sees the
   template text, not the values). The RFC says "Prefix modifiers are not
   applicable to variables that have composite values," but its Appendix A
   algorithm *ignores* the modifier for complex values rather than failing. The
   suite marks both cases `false` (must fail). Upstream issue #57 ("negative-tests
   too strict") proposes removing them, but they are still in the vendored suite.

## Decision

- The **parser is purely syntactic** and follows the RFC section 2 ABNF exactly:
  operators `+ # . / ; ? &`; reserved `= , ! @ |` rejected; `varname` per the
  ABNF (no `-`/`~`); `modifier-level4 = prefix / explode` (at most one, `:N`
  with N in 1..9999 and no leading zero, or `*`); percent-encoded triplets in
  names; errors carry the character position.
- The parser **accepts** `{keys:1}` and `{+keys:1}` (they are valid syntax).
- A **minimal expansion guard** (introduced in M1, replaced by full expansion in
  M3/M4) makes them fail: if a varspec carries a prefix modifier and the
  variable's value is a composite (list or associative array), expansion throws.
  This is the only expansion rule needed for the negative suite at M1.

## Consequences

- The parser is honest to the RFC; the two "too strict" cases are handled at
  expansion, matching the suite's expectation that they fail.
- M3/M4 will replace the guard with real expansion, which enforces the same rule
  (prefix on composite is an error) as part of the expansion algorithm.
- If the upstream suite ever removes those two cases (per issue #57), the guard
  stays correct — it is a genuine RFC rule, not a hack for the suite.
