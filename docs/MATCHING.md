# Matching

`URITemplate.match(_ uri: String) throws -> [String: Value]?` recovers the
variable values that expand to `uri`. It is the inverse of `expand(with:)`:
for any template and values in the supported set, `match(expand(values))`
returns the original values.

- Returns the recovered `[String: Value]` on a match.
- Returns `nil` when `uri` does not match the template (a literal is missing,
  or the URI is longer than the template can consume).
- Throws `MatchError.ambiguousTemplate` when the template's expressions cannot
  be separated unambiguously (see below).

Values are compared after percent-decoding, so a value that was
percent-encoded during expansion is returned in decoded form.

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

The text an expression consumes must be text that expanding that expression
could produce: unreserved characters, `%XX` triplets, the operator's own
punctuation, and (for `+` and `#`) reserved characters. So `{a}` never binds
`x/y` (a raw `/` is not simple-expansion output) and `{a*}` on `x/y` is a
non-match. When a literal after an expression occurs more than once, the
engine tries each occurrence in turn: `{+a}/{b}` on `x/y/z` gives
`a = "x/y"`, `b = "z"`. The search is iterative, remembers failed states, and
gives up after a fixed step budget, in which case the URI is reported as not
matching.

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
  items (distinguished by the presence of `=`).
- **Non-exploded** composites render as a single comma-joined piece. For the
  comma-separated operators (default, `+`, `#`) the piece is split on commas;
  for `.` and `/` (whose separator is not a comma) the whole piece is the
  comma-joined composite and is split on commas. An odd item count is a list;
  an even count greater than two is read as an assoc (the common case).

Because a non-exploded list of an even count and an assoc of the same entry
count render identically, such templates are inherently ambiguous; the engine
reads them as an assoc. Tests avoid this case by using odd-count lists.

## Limitations

- Matching is exact: the URI must be fully consumed and every literal must
  occur. There is no pattern or wildcard matching.
- Templates with adjacent expressions that lack a safe delimiter throw rather
  than guess.
- A non-exploded even-count list is read as an assoc (see above).
