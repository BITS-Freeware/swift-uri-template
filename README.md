# swift-uri-template

URI Templates (RFC 6570, all four levels) for Swift: parse, expand, and match a
URI back to its variables. No dependencies. Works on macOS,
iOS, and Linux. Requires Swift 5.10 or later.

License: MIT.

## Install

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/BITS-Freeware/swift-uri-template.git", from: "0.2.0")
],
targets: [
    .target(name: "MyTarget", dependencies: [
        .product(name: "URITemplate", package: "swift-uri-template")
    ])
]
```

```swift
import URITemplate
```

## Expand a template

A `URITemplate` is built from a template string. It throws if the template is
not valid. `variableNames` lists the variables that it uses.

```swift
let template = try URITemplate("https://example.com/{var}")
let uri = try template.expand(with: ["var": "value"])
// "https://example.com/value"
```

Values are `[String: URITemplate.Value]`. A `URITemplate.Value` is a string, a list of strings, or an
associative array of string pairs:

```swift
// Multiple variables
let t = try URITemplate("/path/{x}/{y}")
try t.expand(with: ["x": "a", "y": "b"])   // "/path/a/b"

// A list, exploded
let files = try URITemplate("/files/{list*}")
try files.expand(with: ["list": ["a", "b", "c"]])   // "/files/a,b,c"

// An associative array, exploded
let assoc = URITemplate.Value.assoc([
    .init(name: "k1", value: "v1"),
    .init(name: "k2", value: "v2"),
])
let q = try URITemplate("/q?{assoc*}")
try q.expand(with: ["assoc": assoc])   // "/q?k1=v1,k2=v2"
```

A variable that is not present in the values map is omitted (the RFC's
"undefined" behavior):

```swift
try URITemplate("/p/{x}").expand(with: [:])   // "/p/"
```

### Convenience: plain strings

If every value is a plain string, you can pass a `[String: String]` directly:

```swift
try URITemplate("/u/{id}").expand(with: ["id": "42"])   // "/u/42"
```

### Convenience: `Encodable`

Build the values from any `Encodable` type. Each top-level key becomes a
variable. Strings, numbers, and booleans are supported, alone and in arrays or
objects, and `null` counts as undefined. The pairs of an object are sorted by
name, because `JSONEncoder` doesn't keep their order; build a `URITemplate.Value.assoc` for
any other order.

```swift
struct Query: Encodable {
    var id: String
    var tags: [String]
}

let t = try URITemplate("/u/{id}?{tags*}")
let values = try URITemplate.Value.values(from: Query(id: "42", tags: ["x", "y"]))
try t.expand(with: values)   // "/u/42?x,y"
```

### Convenience: `URL` and `URLComponents`

```swift
let t = try URITemplate("https://example.com/{var}")
let url = try t.expandURL(with: ["var": "value"])
// URL: https://example.com/value

let c = try URITemplate("https://example.com/{var}?{q}")
let components = try c.expandComponents(with: ["var": "value", "q": "1"])
// components.url: https://example.com/value?1
```

`expandURL` returns `nil` when the expansion has no URL scheme.

## Match a URI back to its variables

`match` recovers the variable values from a URI that was produced by the
template. It returns `nil` when the URI does not match.

```swift
let t = try URITemplate("/path/{x}/{y}")
let values = try t.match("/path/a/b")
// values?["x"] == .string("a")
// values?["y"] == .string("b")
```

Matching recovers list and associative values (exploded and non-exploded).
Two adjacent expressions that share no literal separator and no safe
delimiter cannot be told apart, so such a template throws
`MatchError.ambiguousTemplate`.

## Errors

- `URITemplate.init` throws `TemplateError` for a malformed template (e.g. an
  unterminated expression, a reserved operator, or a bad variable name).
- `expand` throws `ExpansionError` when a prefix modifier is applied to a list
  or an associative array.
- `URITemplate.Value.values(from:)` throws `ValueError` for a value that isn't an object, or
  that nests lists or objects inside one another.
- `match` throws `MatchError.ambiguousTemplate` for a template it cannot
  disambiguate.

## Conformance

The package is held to the public
[uritemplate-test](https://github.com/uri-templates/uritemplate-test) suite;
the vendored data lives in `Tests/Conformance/`. See `docs/PERF.md` for the
performance baseline.

## Web Pages

- [swift-uri-template on bristleconeit.com](https://bristleconeit.com/freeware/swift-uri-template/): what it does, how to install it, and the release notes

## Status

See `ROADMAP.md` and `STATUS.md`.
