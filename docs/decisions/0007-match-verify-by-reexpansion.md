# 0007 — Verify matches by re-expansion; linear matcher budget

## Context

A review of decision 0006 found that the character-set check alone did not
make matches round-trip: named operators ignored names, prefix lengths and
UTF-8 validity were not checked, and `{+a}` decoded `%2F` to `/`. The
backtracking search could also take minutes, because every step rescanned
the URI.

## Decision

- A match is accepted only if each expression's binding, and then the whole
  template, re-expands to the URI. Hex digit case in `%XX` is ignored
  (RFC 3986 section 6.2.2.1).
- For `+` and `#`, values are fully decoded when that round-trips; otherwise
  triplets decoding would not reproduce are kept as text.
- The matcher works on bytes with per-call lookup tables (no shared state),
  makes every expression a choice point, and charges all work to a budget of
  2,000,000 + 16 per URI byte. Exhausting it reports no match.
- Adjacent inseparable expressions are rejected before the search.

## Consequences

- No wrong bindings; some valid but unusual URIs return `nil` (documented in
  docs/MATCHING.md).
- `match` cost is linear in the URI length.
