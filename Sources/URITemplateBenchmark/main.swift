import Foundation
import URITemplate

// M7 benchmark: 100,000 expansions of a level 4 (explode) template.
//
// Usage:
//   swift run URITemplateBenchmark [iterations]
//
// The default iteration count is 100,000. `scripts/check.sh` runs a quick
// mode with a small count to confirm the benchmark builds and runs.

// A level 4 template: it uses the explode modifier (`*`) on a list and an
// associative array, plus the `+` and `/` operators.
let template = try URITemplate(
    "https://example.com/api/{+path}/{id}?{&list*}&{?assoc*}"
)

let values: [String: URITemplate.Value] = [
    "path": .string("users"),
    "id": .string("42"),
    "list": .list(["a", "b", "c"]),
    "assoc": .assoc([.init(name: "k1", value: "v1"),
                     .init(name: "k2", value: "v2")]),
]

let iterations: Int
if CommandLine.arguments.count > 1 {
    iterations = Int(CommandLine.arguments[1]) ?? 100_000
} else {
    iterations = 100_000
}

// Warm up so the first expansion is not measured.
_ = try template.expand(with: values)

let clock = ContinuousClock()
let start = clock.now
var sink = ""
for _ in 0..<iterations {
    sink = try template.expand(with: values)
}
let end = clock.now
let duration = end - start

let totalNs = Double(duration.components.seconds) * 1_000_000_000.0
    + Double(duration.components.attoseconds) / 1_000_000_000.0
let totalMs = totalNs / 1_000_000.0
let perNs = totalNs / Double(iterations)

print("template: \(template.template)")
print("iterations: \(iterations)")
print(String(format: "total: %.3f ms", totalMs))
print(String(format: "per expansion: %.1f ns", perNs))
print("sample: \(sink)")
