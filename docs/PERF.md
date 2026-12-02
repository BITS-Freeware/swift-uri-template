# Performance

Benchmark: 100,000 expansions of a level 4 (explode) template.

Template:

    https://example.com/api/{+path}/{id}?{&list*}&{?assoc*}

Values:

    path  = "users"
    id    = "42"
    list  = ["a", "b", "c"]
    assoc = {k1: v1, k2: v2}

Run with:

    swift run URITemplateBenchmark            # 100,000 iterations
    swift run URITemplateBenchmark 1000       # quick mode

## Result

| Date       | Machine            | Iterations | Total    | Per expansion |
|------------|--------------------|------------|----------|---------------|
| 2026-12-02 | Apple silicon (macOS) | 100,000 | 643.0 ms | 6,430 ns      |

The benchmark is a debug build (`swift run`), so these numbers are not
optimized. They are recorded to track regressions, not to advertise speed.

`scripts/check.sh` runs a quick mode (1,000 iterations) to confirm the
benchmark builds and runs; it does not record the timing.
