# 0004 — Matching: safe-delimiter rule and composite recovery

## Context

M6 adds `template.match(_ uri:)`, the inverse of `expand`. The engine walks
the template left to right, consuming the URI. Literals are matched verbatim;
an expression is bounded by a following literal, the end of the URI, or — when
two expressions are adjacent — the following expression's operator prefix
character.

The hard case is adjacent expressions with no literal between them. The
boundary is the following operator's prefix character, but that character is
only a usable boundary when the current expression's value cannot contain it.
`+` and the default operator add no prefix character at all, so they provide
no boundary. Of the prefixed operators, `#`, `/`, `;`, `?`, `&` use reserved
characters and `.` uses an unreserved one.

## Decision

Treat an **unreserved** prefix character as a safe boundary and a **reserved**
one as ambiguous. Concretely, only a following `.` operator yields a safe
delimiter; every other adjacent pair throws `MatchError.ambiguousTemplate`.

This is deliberately conservative. It never produces a wrong match, at the
cost of rejecting templates that could in principle be matched (e.g.
`{a}{#b}`, where the default operator percent-encodes `#` and so could not
emit a literal `#`). The alternative — trying to match and backtracking on
failure — is more permissive but risks silently returning the wrong values,
which is worse for a matching API.

Composite recovery: exploded composites render one item per piece (a list is
bare items, an assoc is `name=value` items). Non-exploded composites render as
a single comma-joined piece; for `.` and `/` (whose separator is not a comma)
the whole piece is the composite and is split on commas. An odd item count is
a list; an even count greater than two is read as an assoc. A non-exploded
even-count list and an assoc of the same entry count render identically and
are inherently ambiguous; the engine reads them as an assoc.

## Consequences

- `match(expand(values))` round-trips for the supported set, verified by a
  1,000-case seeded test that avoids the inherently ambiguous cases (odd-count
  lists, lowercase values disjoint from uppercase literals).
- Templates with adjacent expressions lacking a safe delimiter throw rather
  than guess; this is documented in `docs/MATCHING.md`.
- The conservative rule is a known limitation, not a bug; loosening it later
  would require backtracking and is out of scope for M6.
