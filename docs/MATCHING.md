# Matching

`URITemplate.match(_ uri: String) throws -> [String: URITemplate.Value]?` recovers the
variable values that expand to `uri`. It is the inverse of `expand(with:)`:
for any template and values in the supported set, `match(expand(values))`
returns the original values.

`match` first looks for values that re-expand to exactly `uri`. When there
are none, it still accepts loosely encoded URIs, as real clients send them:
`+`, `:`, `/`, `?` and other sub-delimiters left unencoded in a query value,
needlessly encoded characters such as `%41`, and raw non-ASCII text. Such a
binding may not re-expand to the URI. `matchStrict(_:)` skips that second
step: it returns only bindings that round-trip, and everything below about
the round-trip guarantee describes it (and every `match` result that has an
exact reading).

- Returns the recovered `[String: URITemplate.Value]` on a match.
- Returns `nil` when `uri` does not match the template (a literal is missing,
  or the URI is longer than the template can consume).
- Throws `MatchError.ambiguousTemplate` when the template's expressions cannot
  be separated unambiguously (see below).

Values are returned percent-decoded, so a value that was percent-encoded
during expansion comes back in decoded form (see the round-trip guarantee
below for `+` and `#`).

## How a match is found

The engine walks the template's parts left to right, consuming the URI:

- **Literals** are matched verbatim (after the same percent-encoding that
  `expand` applies to them).
- **Expressions** are bounded by whatever follows:
  - a **literal** — the expression is everything up to the literal;
  - the **end of the URI** — the expression is the rest of the URI;
  - another **expression** — the boundary is the following expression's
    operator prefix character, which is usable only when it is a *safe
    delimiter* (below).

A single expression at the end of the template is always matchable: it simply
consumes the rest of the URI.

## Round-trip guarantee and backtracking

Every binding `matchStrict` returns re-expands to the matched URI, up to the case
of percent-encoding hex digits (RFC 3986 section 6.2.2.1): `expand(match(u))`
equals `u` apart from `%2f` versus `%2F`. A URI that no values could expand
to returns `nil` (for example `{a}` on `%41`, since `A` is never encoded;
`{?a}` on `?b=1`; `{a:3}` on `abcdef`; `/{a}` on `/%FF`, which is not UTF-8).

How the engine gets there:

- An expression may only consume text its expansion could produce:
  unreserved characters, `%XX` triplets, the operator's punctuation, and
  (for `+` and `#`) reserved characters. So `{a}` never binds `x/y`.
- Each expression is a choice point. It may end at any occurrence of the
  next literal, at a `.` when a `.` expression follows (or wherever the
  following expressions can all be empty), or at the end of the URI.
  Candidates are tried shortest first: `{+a}/{b}` on `x/y/z` gives
  `a = "x/y"`, `b = "z"`.
- When every part is placed, each expression's text is decoded into values
  and re-expanded; then the whole template is re-expanded with the merged
  values. The match is accepted only if both reproduce the text. Otherwise
  the search backtracks.
- For `+` and `#`, which keep `%XX` triplets, a value is fully decoded when
  that re-expands to the text (`a%20b` gives `a b`); otherwise triplets that
  decoding would not reproduce are kept as text (`%2F` gives `%2F`, since
  `/` would re-expand to `/`).
- The search is iterative, remembers failed states, and uses lookup tables
  so each step is constant time. All work is charged to a budget of
  2,000,000 + 16 per URI byte; running out reports no match.

## Which templates match

A template is matchable when every expression is separated from the next by
either a literal or a safe delimiter.

- **Separated by a literal** — always matchable. The literal is a fixed,
  known boundary. Example: `{a}-{b}`, `{?a}&{&b}`.
- **Adjacent expressions** — matchable only when the following expression's
  operator prefix is a safe delimiter.

### Safe delimiters

When two expressions are adjacent, the boundary is the following expression's
operator prefix character. That character is a safe delimiter only when the
current expression's value cannot contain it. The rule used:

| following operator | prefix | safe delimiter? |
|--------------------|--------|-----------------|
| default            | (none) | no — no boundary character |
| `+`                | (none) | no — no boundary character |
| `#`                | `#`    | no — reserved |
| `/`                | `/`    | no — reserved |
| `;`                | `;`    | no — reserved |
| `?`                | `?`    | no — reserved |
| `&`                | `&`    | no — reserved |
| `.`                | `.`    | **yes** — unreserved |

Only `.` is unreserved, so only a following `.` operator provides a safe
boundary. This is a deliberately conservative rule: it never produces a wrong
match, at the cost of rejecting some templates that could in principle be
matched (for example `{a}{#b}`, where the default operator percent-encodes
`#` and so could not emit a literal `#`). Such templates throw
`MatchError.ambiguousTemplate` instead.

Examples:

- `{a}{b}` — ambiguous (no boundary).
- `{a}{+b}` — ambiguous (no boundary).
- `{a}{#b}`, `{a}{/b}`, `{a}{;b}`, `{a}{?b}`, `{a}{&b}` — ambiguous (reserved
  prefix).
- `{+a}{.b}` — matchable (`.` is a safe boundary).

## Composite values

Matching recovers composite (list and assoc) values:

- **Exploded** composites render one item per piece, so each piece maps to one
  item. A list is a run of bare items; an assoc is a run of `name=value`
  items (distinguished by the presence of `=`). For named operators a run of
  pieces named after the variable is a list.
- **Non-exploded** composites render as a single comma-joined piece, split on
  commas. One item is a string, an even count greater than two is read as an
  assoc (the common case), anything else as a list. A single non-exploded
  value is never split on the operator separator (`{.a}` on `.x.y` gives
  `a = "x.y"`, since `.` is unreserved).
- **Several varspecs** take one piece each, in order; when there are fewer
  pieces the trailing variables are undefined, and the last variable takes
  any extra pieces. Named operators match pieces to varspecs by name, so
  `{?x,y}` on `?y=2` leaves `x` undefined.

When one text has two readings (an exploded assoc or a plain list, a string
or a one-item list), the second is tried if the first does not re-expand.

Because a non-exploded list of an even count and an assoc of the same entry
count render identically, such templates are inherently ambiguous; the engine
reads them as an assoc. Tests avoid this case by using odd-count lists.

## Limitations

- Matching is exact: the URI must be fully consumed and every literal must
  occur. There is no pattern or wildcard matching.
- Templates with adjacent expressions that lack a safe delimiter throw
  `ambiguousTemplate`, whatever the URI.
- A non-exploded even-count list is read as an assoc (see above).
- The binder tries a few readings, not every one. So `match` is sound (no
  wrong bindings) but not complete: some URIs that values could produce
  still return `nil`, mostly expressions with several composite or empty
  varspecs, exploded `{.a*}` items that contain `.`, and prefix values in
  `+`/`#` that contain a raw `%`.
- A non-ASCII URI never matches strictly, since expansion output is always
  ASCII; lenient `match` reads raw non-ASCII text as it is.
