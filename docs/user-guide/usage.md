# Usage Guide

The examples call the installed binary, `swift-complexity` (Homebrew installs
it under that name). From a source checkout, replace `swift-complexity` with
`swift run SwiftComplexityCLI`.

## Basic Usage

### Analyze a Single File

```bash
swift-complexity path/to/YourFile.swift
```

### Analyze a Directory

```bash
swift-complexity path/to/directory
```

### Recursive Directory Analysis

```bash
swift-complexity path/to/directory --recursive
```

## Command Line Options

### Required Arguments

- `<paths>` - Swift files or directories to analyze

### Output Options

- `--format <format>` - Output format: `text`, `json`, `xml`, `xcode`, `sarif` (default: `text`). See [Output Formats](output-formats.md)
- `--verbose` - Print the configuration and each file as it is analyzed
- `--explain` - List the lines behind each complexity value. See [Explaining a Score](#explaining-a-score)

### Analysis Options

- `--threshold <number>` - Complexity threshold. Only functions that reach it are shown, and the exit code is 1 if any does
- `--config <path>` - Path to a per-type threshold config file (YAML). Defaults to `.swift-complexity.yml` in the current directory if present
- `--baseline <path>` - An earlier `--format json` report. Only violations that are new or worse than it are shown and fail the run. Needs a threshold. See [Comparing Against a Baseline](baseline.md)
- `--cyclomatic-only` - Report and gate on cyclomatic complexity only. The other metric is left out of the table and never counted against the threshold
- `--cognitive-only` - Report and gate on cognitive complexity only. The other metric is left out of the table and never counted against the threshold
- `--recursive` - Recursively analyze subdirectories
- `--report-suppressions` - Print every function or type with a `// swift-complexity:disable` comment, and its current metric values, to stderr

### Index-Backed Options

These need a binary built with the `IndexStore` trait (Homebrew and release
binaries have it) and the index store that `swift build` produces.

- `--lcom4` - Show LCOM4 class cohesion
- `--coupling` - Show type coupling (fan-in, fan-out, instability). See [Type Coupling Metrics](coupling-metrics.md)
- `--index-store-path <path>` - Index store to read. Required by `--lcom4` and `--coupling`. See [Index store location](#index-store-location) for the path
- `--toolchain-path <path>` - Swift toolchain path. Required on Linux, optional on macOS

#### Index store location

`swift build` writes the index store to a directory that depends on the Swift
version, because Swift 6.4 changed SwiftPM's default build system:

| Swift | Index store |
| --- | --- |
| 6.4 or later | `.build/out` |
| 6.3 or earlier | `.build/debug/index/store` |

With `swift build --build-system native`, Swift 6.4 still writes to
`.build/debug/index/store`.

A path that does not exist stops the run with an error. A directory that
exists but holds no index data does not stop it. The run prints a warning to
stderr and continues without index data: LCOM4 reads each type from its own
file, so it misses extensions in other files, and coupling has nothing to
count.

A store left behind by an earlier build is not empty, so it draws no warning
and its results describe the code as it was then. After moving to Swift 6.4,
check that the path you pass is the one in the table.

### Filtering Options

- `--exclude <pattern>` - Skip files whose path matches a regular expression. The pattern is not a glob: `*Test*.swift` matches nothing, so write `Test.*\.swift$` instead. Repeat the option for several patterns. With `--index-store-path`, an extension in a matching file no longer counts toward the type's LCOM4 either, even when that file is not among the analyzed paths (e.g. `--exclude '/Tests/'` keeps extensions in test code out)

## Examples

### Basic Analysis

```bash
# Analyze current directory
swift-complexity .

# Analyze specific file with verbose output
swift-complexity Sources/MyFile.swift --verbose
```

### Output Formats

```bash
# JSON output for tool integration
swift-complexity Sources --format json > complexity.json

# XML output for reporting tools
swift-complexity Sources --format xml > complexity.xml
```

### Filtering and Thresholds

```bash
# Set complexity threshold
swift-complexity Sources --threshold 10

# Fail only on violations that are new or worse than an earlier report
swift-complexity Sources --recursive --format json > baseline.json
swift-complexity Sources --recursive --threshold 10 --baseline baseline.json

# Exclude test and mock files (regular expressions, one --exclude each)
swift-complexity Sources --recursive --exclude 'Tests?\.swift$' --exclude 'Mock'

# Recursive analysis excluding the build directory
swift-complexity . --recursive --exclude '/\.build/'
```

### Specific Metrics

```bash
# Only cyclomatic complexity
swift-complexity Sources --cyclomatic-only

# Only cognitive complexity
swift-complexity Sources --cognitive-only

# Fail (exit code 1) only when cognitive complexity reaches 10; cyclomatic
# complexity is ignored by the threshold, the Xcode diagnostics and SARIF
swift-complexity Sources --cognitive-only --threshold 10
```

## Per-Type Complexity Thresholds

Different layers and features often warrant different complexity budgets. You can
assign thresholds per nominal type (class/struct/enum/actor, and extensions) using
a YAML configuration file. The tool reads `.swift-complexity.yml` from the current
directory automatically, or you can pass an explicit path with `--config`.

```yaml
# .swift-complexity.yml
defaultThreshold: 10            # Fallback for types that match no rule (optional)
rules:
  - prefix: Toilet              # Feature grouping (matches type name prefix)
    threshold: 12
  - prefix: User
    threshold: 8
  - suffix: Repository          # Layer grouping (matches type name suffix)
    threshold: 5
  - suffix: UseCase
    threshold: 15
```

### How a threshold is resolved

For each function, the effective threshold is resolved from its nearest enclosing
type name:

1. Collect every rule whose `prefix` and/or `suffix` matches the type name (a rule
   with both must match both).
2. If any rules match, the **strictest (lowest)** threshold wins. For example,
   `ToiletRepository` matches `prefix: Toilet` (12) and `suffix: Repository` (5),
   so its threshold is **5**.
3. If no rule matches (or the function is a free/top-level function), fall back to
   `--threshold` if provided, otherwise `defaultThreshold`. The CLI `--threshold`
   overrides `defaultThreshold`.

A function is flagged when either its cyclomatic or cognitive complexity reaches
the effective threshold. When a config (or `--threshold`) is active, only flagged
functions are shown and the tool exits with code `1` if any function is flagged.

```bash
# Auto-discovers .swift-complexity.yml in the current directory
swift-complexity Sources --recursive

# Or point at a specific config file
swift-complexity Sources --recursive --config config/complexity.yml
```

## Explaining a Score

`--explain` lists the constructs that produced each value, with the line and
column where each one starts. It works with the `text`, `json` and `xml`
formats; `xcode` and `sarif` ignore it. The complexity values are the same
with and without the option.

```bash
swift-complexity Sources/Data.swift --threshold 10 --explain
```

```text
Contributions:
processData (line 1)
  cognitive 12, 7 from nesting (threshold 10 reached)
    2:5      for     +1
    3:9      if      +2 (nesting 1)
    7:9      if      +2 (nesting 1)
    8:13     for     +3 (nesting 2)
    9:17     if      +4 (nesting 3)
  cyclomatic 6, 1 is the base value
    2:5      for     +1
    3:9      if      +1
    7:9      if      +1
    8:13     for     +1
    9:17     if      +1
```

The points under `cognitive` add up to the cognitive complexity. The points
under `cyclomatic` add up to the cyclomatic complexity minus 1, the base value
of every function. Moving lines 8 to 12 of this example into a function of
their own takes 7 points off the cognitive complexity of `processData`: the
two cognitive entries in that range are worth 3 and 4.

With `--lcom4`, `--explain` also lists the groups behind each LCOM4 of 2 or
more. A group is a set of methods that share a property or call one another,
and LCOM4 is the number of groups:

```text
LCOM4 groups:
ReportService (line 4)
  1. export(to:), render(), using formatter, template
  2. load(id:), save(_:), using store
  3. init()
```

Each group is a candidate for a type of its own: its methods can move
together with the properties listed after `using`. A group with no property,
like `init()` here, uses no state of the type that the analysis can see, so
it is rarely a reason to split anything. A group of a single method is weak
evidence too: other code may read or write its properties directly, so check
those uses before moving the method.

Reading the list:

- `(nesting N)` is the part of the points that comes from the nesting level.
  Cyclomatic complexity has no nesting.
- An `if` or `guard` with several conditions is one cyclomatic entry worth one
  point per condition.
- Cognitive complexity does not count the first `&&` or `||` of a sequence, so
  that operator is not listed.
- For `#if`, only the clause with the highest score is listed, because only
  that clause is counted.
- With `--cyclomatic-only` or `--cognitive-only`, the text output lists that
  metric only. JSON and XML always carry both lists.
- Columns count UTF-8 bytes. On a line with non-ASCII characters before the
  construct, the column is larger than the one an editor shows.

## Suppressing Specific Violations

When a declaration's complexity is unavoidable and reviewed on purpose, add a
`// swift-complexity:disable` comment directly above it. The comment works on
function-level declarations (function, initializer, deinitializer, subscript,
or computed property) for `cyclomatic`/`cognitive`, and on type declarations
(class/struct/actor) for `lcom4`. There is no separate "disable next line" form
and no matching "enable" comment — the comment always applies to exactly the
one declaration it immediately precedes.

```swift
// swift-complexity:disable
func parseLegacyFormat(_ input: String) -> Document {
    // A large switch statement kept for backward compatibility.
    ...
}

// swift-complexity:disable cognitive
func stateMachine(_ event: Event) {
    // Only cognitive complexity is suppressed; cyclomatic is still checked.
    ...
}

// swift-complexity:disable lcom4
class LegacyOrderManager {
    // Low cohesion is accepted while an incremental refactor is tracked
    // elsewhere; member functions are still checked for complexity.
    ...
}
```

- A bare `// swift-complexity:disable` suppresses every metric **of that
  declaration itself**: `cyclomatic` and `cognitive` on a function,
  `lcom4` and `coupling` on a type. A bare disable above a type never cascades to its
  member functions — suppress each function individually if needed.
- Above a subscript or property whose accessors are written out (`get`/`set`,
  or `willSet`/`didSet` observers), the comment applies to each accessor. A
  comment directly above one accessor applies to that accessor only.
- Naming specific metrics (`cyclomatic`, `cognitive`, `lcom4`, space- or
  comma-separated) suppresses only those, leaving the others checked as usual.
- A metric name that does not apply to the declaration level (e.g. `lcom4`
  above a function, or `cyclomatic` above a class) suppresses nothing.
- An unrecognized metric name suppresses nothing for that comment — suppression
  fails closed on a typo instead of silently disabling every metric.
- `///` documentation comments are never treated as a directive, so a doc
  comment above a suppressed declaration is unaffected.
- Suppressed values are still computed and shown in every output format; only
  the threshold judgment (and therefore exit code 1, and any warning in
  `xcode`/`sarif` output) is skipped for the suppressed metric.

Run with `--report-suppressions` to print every suppressed function and type
with its current metric values to stderr, so suppression comments stay visible
instead of silently hiding violations:

```bash
swift-complexity Sources --recursive --threshold 10 --report-suppressions
```

### Complex Examples

```bash
# Sources and tests as JSON, without generated code
swift-complexity Sources Tests \
  --recursive \
  --format json \
  --threshold 15 \
  --exclude 'Generated' --exclude '\.pb\.swift$'

# Quick complexity check for pull requests
swift-complexity $(git diff --name-only HEAD~1 | grep "\.swift$")
```

## Integration with Build Systems

### Xcode Build Phase

Add a "Run Script" build phase:

```bash
if which swift-complexity >/dev/null; then
  swift-complexity Sources --threshold 10
else
  echo "warning: swift-complexity not found"
fi
```

### GitHub Actions

```yaml
- name: Check Code Complexity
  run: |
    swift-complexity Sources Tests \
      --recursive \
      --format json \
      --threshold 15 > complexity-report.json
```

### Makefile

```makefile
complexity:
	swift-complexity Sources --recursive --threshold 10

complexity-report:
	swift-complexity Sources --format json > complexity-report.json
```

## Exit Codes

- `0` - The analysis ran and no gate failed
- `1` - A function reached its complexity threshold, or a configured coupling
  threshold was reached. The same code is returned when the run itself fails:
  a path that does not exist, a config file that cannot be read, mutually
  exclusive flags, or `--lcom4` / `--coupling` without their requirements.
  A failed run prints a line starting with `Error:`, which tells the two apart
- `64` - Invalid command-line arguments (an unknown option, a missing value)

LCOM4 never changes the exit code. Every format shows the LCOM4 values, and
the `xcode` and `sarif` formats flag an LCOM4 of 3 or more as a warning or
error.

A file with syntax errors does not fail the run: swift-syntax recovers, and the
tool analyzes what it can parse.
