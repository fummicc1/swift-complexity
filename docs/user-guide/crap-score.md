# CRAP Score

A complexity threshold and a total coverage figure can both pass while a
complex function has no tests at all. The CRAP score (Change Risk
Anti-Patterns) combines the two per function:

```console
CRAP = complexity² × (1 − coverage)³ + complexity
```

`complexity` is cyclomatic complexity and `coverage` is the function's line
coverage from 0 to 1. A fully covered function scores its complexity. An
untested function with complexity 5 scores 30, which is the threshold from
the original definition of the metric.

swift-complexity does not read coverage reports. This page shows how to join
its JSON output with the coverage report your tests already produce. A script
in this repository does the join:
[`Examples/CRAPReport/crap-report.swift`](../../Examples/CRAPReport/crap-report.swift).

## Requirements

- swift-complexity 1.7.0 or later. The script matches functions by the
  `location` and `endLocation` of each function, and `endLocation` was added
  in 1.7.0.
- A coverage report from either `xcodebuild` (xccov) or `swift test`
  (llvm-cov).
- A Swift toolchain to run the script. It uses Foundation only, so you can
  copy the file into your project or run it from a checkout of this
  repository.

## Swift packages (`swift test`)

```bash
swift test --enable-code-coverage
swift-complexity Sources --recursive --format json > complexity.json
swift crap-report.swift complexity.json \
  --llvm-cov "$(swift test --show-codecov-path)"
```

## Xcode projects (`xcodebuild`)

```bash
xcodebuild test -scheme MyApp -destination 'platform=iOS Simulator,name=iPhone 16' \
  -enableCodeCoverage YES -resultBundlePath Tests.xcresult
xcrun xccov view --report --json Tests.xcresult > xccov.json
swift-complexity MyApp --recursive --format json > complexity.json
swift crap-report.swift complexity.json --xccov xccov.json
```

Run the tests and swift-complexity on the same checkout, and run the script
from the directory where you ran swift-complexity. The coverage report stores
absolute paths, and the script resolves the paths in `complexity.json`
against the current directory to find the same files.

## Output

The script prints a Markdown table, worst score first. These rows are from
the report for the sample package in
[`Examples/CRAPReport/Sample`](../../Examples/CRAPReport/Sample):

```console
| CRAP | Complexity | Coverage | Function | Location |
| ---: | ---: | ---: | --- | --- |
| 6.0 | 2 | 0% | `load` | Sources/Sample/Model.swift:117 |
| 6.0 | 2 | 0% | `body` | Sources/Sample/Views.swift:31 |
| 4.0 | 4 | 100% | `subscript.get` | Sources/Sample/Model.swift:42 |
| 3.3 | 3 | 67% | `wrappedValue.set` | Sources/Sample/Model.swift:15 |

Scored functions: 36. Without a coverage record (not scored): 1.
```

Pass `--threshold 30` to exit with code 1 when any score is above 30.

## How functions are matched

The script matches functions by line range.

- **xccov** reports the line of a function's opening brace. For a signature
  that spans several lines, that is not the line of the `func` or `init`
  keyword, so matching on the start line misses those functions. The script
  assigns each xccov function to the innermost reported function whose
  `location`–`endLocation` range contains that line.
- **llvm-cov** reports regions with a start and an end. The script takes the
  function whose first region ends exactly at `endLocation`.

On this repository's own sources and on the sample package, both methods
matched every function that has a coverage record (225 functions), and the
two formats gave the same line coverage for each of them. Matching on the
start line alone matched 183 of the 225.

Two details make the formats agree:

- llvm-cov records each closure as a separate function, and xccov counts a
  closure's lines in the function that contains it. The script merges
  closures into the containing function for llvm-cov.
- Lines inside an inactive `#if` block are not executable and are left out.

## Functions that are not scored

A function without a coverage record is left out of the table and counted in
the summary line below it. This happens when the function is not compiled in the build
that ran the tests: code inside an inactive `#if` branch, or a file that
belongs to a target or trait the test build did not include. swift-complexity
analyzes syntax only, so it reports such functions. Scoring them as 0%
covered would put uncompiled code at the top of the table.

A nested function is reported and scored on its own. The coverage of the
outer function includes the nested function's lines, as in xccov's report.
The complexity of the outer function does not include the nested function's.

## Differences from SwiftLint's complexity

A common way to get per-function complexity for a CRAP score is SwiftLint's
`cyclomatic_complexity` rule with the threshold lowered. On the sample
package, swift-complexity scored 22 declarations at 2 or more. SwiftLint
0.63.2 with `warning: 0` reported 6 of them:

- Every declaration SwiftLint reported was a `func`. Computed properties,
  accessors, subscripts and `deinit` were not reported, so a `set` accessor
  with complexity 3 had no score.
- A function whose only branch is a ternary operator was not reported.
  swift-complexity counts the ternary operator, `??`, and each additional
  condition in an `if` or `guard`.

Scores from the two tools are not interchangeable. Pick one source of
complexity and keep it when comparing scores over time.
