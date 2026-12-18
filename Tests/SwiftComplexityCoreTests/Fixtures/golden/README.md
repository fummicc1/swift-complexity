# Golden fixtures for backward-compatibility regression tests

These files freeze the JSON output of the CLI **before** the coupling-metrics
feature (generated at commit `6aa21d0`, the `feature/coupling-metrics` branch
point). The regression test asserts that analysis without `--coupling` still
produces semantically identical output.

The goldens were later regenerated once to add the optional `endLocation`
field to every function. That regeneration was checked to be purely additive:
deleting every `endLocation` key from the new files yields the original
goldens exactly.

## Comparison contract

Raw output bytes are NOT comparable: `JSONEncoder` emits object keys in a
nondeterministic order (varies per process), and `Set<SuppressedMetric>`
encodes as an unordered array. The goldens are therefore stored in a
**canonical form**, and the test must canonicalize the current output the same
way before comparing:

1. Make `filePath` values repo-relative (strip the absolute repo-root prefix).
2. Sort all object keys.
3. Sort every `suppressedMetrics` array.
4. Drop the top-level `toolVersion` from the current output. The goldens
   predate that key, and its value changes with every release.

Everything else (file order, function order, all values) is deterministic and
must match exactly.

## Regeneration

Only regenerate from a commit that predates the change under test, otherwise
the regression guarantee is lost:

```bash
swift build
FIX=Tests/SwiftComplexityCoreTests/Fixtures
BIN=.build/debug/SwiftComplexityCLI
NORM='walk(if type=="object" and has("suppressedMetrics") and (.suppressedMetrics != null) then .suppressedMetrics |= sort else . end)'
# jq must run BEFORE the path relativization: the raw encoder output escapes
# slashes ("\/"), so sed would silently match nothing on it.
"$BIN" "$FIX" --format json --recursive \
  | jq -S "$NORM" | sed "s|$(pwd)/||g" > "$FIX/golden/complexity_plain.json"
"$BIN" "$FIX" --format json --recursive --lcom4 --index-store-path .build/debug/index/store \
  | jq -S "$NORM" | sed "s|$(pwd)/||g" > "$FIX/golden/complexity_lcom4.json"
```

Note: `GoldenCompatibilityTests` pins the exact fixture file list that existed
at generation time, so new fixture files added for later features do not
affect this test. Extending the pinned list requires regenerating the goldens
from a pre-change commit.

The comparison runs on macOS only: the goldens are generated on macOS, and
Foundation's JSON encoding/parsing differs slightly on Linux — platform
variance is not what this regression gate measures. Linux behavior is covered
by the CI integration steps.
