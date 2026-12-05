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

### Analysis Options

- `--threshold <number>` - Complexity threshold. Only functions that reach it are shown, and the exit code is 1 if any does
- `--config <path>` - Path to a per-type threshold config file (YAML). Defaults to `.swift-complexity.yml` in the current directory if present
- `--cyclomatic-only` - Report and gate on cyclomatic complexity only. The other metric is left out of the table and never counted against the threshold
- `--cognitive-only` - Report and gate on cognitive complexity only. The other metric is left out of the table and never counted against the threshold
- `--recursive` - Recursively analyze subdirectories
- `--report-suppressions` - Print every function or type with a `// swift-complexity:disable` comment, and its current metric values, to stderr

### Index-Backed Options

These need a binary built with the `IndexStore` trait (Homebrew and release
binaries have it) and the index store that `swift build` produces.

- `--lcom4` - Show LCOM4 class cohesion
- `--coupling` - Show type coupling (fan-in, fan-out, instability). See [Type Coupling Metrics](coupling-metrics.md)
- `--index-store-path <path>` - Index store to read, for example `.build/debug/index/store`. Required by `--lcom4` and `--coupling`
- `--toolchain-path <path>` - Swift toolchain path. Required on Linux, optional on macOS

### Filtering Options

- `--exclude <pattern>` - Skip files whose path matches a regular expression. The pattern is not a glob: `*Test*.swift` matches nothing, so write `Test.*\.swift$` instead. Repeat the option for several patterns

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
