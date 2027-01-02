# swift-complexity

[![CI](https://github.com/fummicc1/swift-complexity/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/fummicc1/swift-complexity/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/fummicc1/swift-complexity)](https://github.com/fummicc1/swift-complexity/releases)
[![License](https://img.shields.io/github/license/fummicc1/swift-complexity)](LICENSE)

swift-complexity measures how hard Swift code is to follow and to change:
cyclomatic and cognitive complexity per function, cohesion (LCOM4) and coupling
per type. It runs as a CLI, a GitHub Action, an Xcode build plugin and an MCP
server, and can fail a build when a function reaches a threshold.

```text
File: /path/to/Sources/ComplexityAnalyzer.swift
| Function/Method      | Cyclomatic | Cognitive  |
+----------------------+------------+------------+
| analyzeFunction      | 3          | 2          |
| calculateTotal       | 5          | 7          |
+----------------------+------------+------------+
Total: 2 functions, Average Cyclomatic: 4.0, Average Cognitive: 4.5

Class Cohesion (LCOM4):
| Class/Struct              | Type   | LCOM4 | Methods | Properties | Cohesion   |
+---------------------------+--------+-------+---------+------------+------------+
| ComplexityAnalyzer        | actor  | 1     | 5       | 3          | high       |
| FileProcessor             | struct | 2     | 8       | 4          | moderate   |
+---------------------------+--------+-------+---------+------------+------------+
```

The values are illustrative. The cohesion table appears with `--lcom4`.

To try the function-level metrics without installing anything, paste code into
the [web interface](https://swift-complexity.fummicc1.dev).

## Metrics

| Metric | Per | What it tells you | Needs |
| --- | --- | --- | --- |
| [Cyclomatic complexity](docs/user-guide/complexity-metrics.md#cyclomatic-complexity) | function | The number of linearly independent paths through the code | Source files |
| [Cognitive complexity](docs/user-guide/complexity-metrics.md#cognitive-complexity) | function | How difficult the code is for a person to understand; nesting weighs more | Source files |
| [LCOM4](docs/user-guide/lcom4.md) | type | The number of groups of methods that share no state and do not call each other; 1 means the type is cohesive | The index store of a build |
| [Coupling](docs/user-guide/coupling-metrics.md) | type | Fan-in, fan-out and instability over the project's reference graph, plus a hotspot ranking of complexity violations by fan-in | The index store of a build |

## Installation

On macOS the recommended path is [Homebrew](https://brew.sh):

```bash
brew install fummicc1/tap/swift-complexity
```

Pre-built binaries are also available from
[GitHub Releases](https://github.com/fummicc1/swift-complexity/releases) as
tarballs and Swift Artifact Bundles, or via
`nest install fummicc1/swift-complexity`. To build from source, see the
[Installation Guide](docs/user-guide/installation.md).

The examples below use `swift-complexity`, the name of the binary Homebrew
installs. A release tarball or a source build names it `SwiftComplexityCLI`;
inside a clone of this repository, `swift run SwiftComplexityCLI` runs it too.

## Quick Start

```bash
# Analyze a directory and fail when a function reaches the threshold
swift-complexity Sources --recursive --threshold 10

# List the lines behind each value
swift-complexity Sources --recursive --threshold 10 --explain

# Other output formats: json, xml, xcode, sarif
swift-complexity Sources --recursive --format json

# Skip files whose path matches a regular expression
swift-complexity Sources --recursive --exclude 'Tests?\.swift$'
```

The tool exits with code 1 when the cyclomatic or cognitive complexity of any
function reaches the threshold (`value >= threshold`), so a CI job or a Git
hook can fail on it. A failed run (a path that does not exist, an unreadable
config file) also returns 1; see
[Exit Codes](docs/user-guide/usage.md#exit-codes).

LCOM4 and coupling read the index store that a build produces:

```bash
swift build
swift-complexity Sources --recursive --lcom4 --coupling \
  --index-store-path .build/debug/index/store
```

With Swift 6.4 or later, `swift build` writes the index store to `.build/out`;
pass that path instead.

The [Usage Guide](docs/user-guide/usage.md) lists every option.

## Integrations

### GitHub Action

Add a complexity gate with inline PR annotations in one step (requires
`v1.2.0` or later):

```yaml
permissions:
  contents: read
  security-events: write

steps:
  - uses: actions/checkout@v5

  - name: Analyze complexity
    id: analysis
    uses: fummicc1/swift-complexity@v1
    with:
      paths: Sources
      threshold: "10"

  - uses: github/codeql-action/upload-sarif@v3
    if: always()
    with:
      sarif_file: ${{ steps.analysis.outputs.report-file }}
```

See the [CI Integration guide](docs/user-guide/ci-integration.md) for all
inputs, report-only setups, and a plain-CLI alternative.

### Xcode Build Tool Plugin

The plugin runs the analysis on every build and shows each violation in the
Xcode editor at the function's declaration. A build fails when a function
reaches its threshold.

![Xcode Output](docs/imgs/xcode-output.png)

```swift
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "YourProject",
    dependencies: [
        // v1.10.0 — pin the release commit; a version requirement does not resolve (see below)
        .package(
            url: "https://github.com/fummicc1/swift-complexity.git",
            revision: "b9db395dbaceddbffab4bba2c032c86bd2de8bfb"
        )
    ],
    targets: [
        .target(
            name: "YourTarget",
            plugins: [
                .plugin(name: "SwiftComplexityPlugin", package: "swift-complexity")
            ]
        )
    ]
)
```

Pin the release commit rather than a version: swift-complexity depends on the
untagged `indexstore-db`, and SwiftPM rejects a version requirement (`from:` /
`exact:`) on a package with such a dependency. Each release's commit is listed on
the [Releases](https://github.com/fummicc1/swift-complexity/releases) page.

The [Xcode Build Tool Plugin guide](docs/user-guide/xcode-plugin.md) covers
Xcode projects, threshold precedence, and limitations (coupling and LCOM4
gates run in CI only).

### MCP Server and Claude Plugin

The MCP server exposes the analysis as tools for LLM agents such as Claude
Code:

```bash
brew install fummicc1/tap/swift-complexity-mcp
```

```json
{
  "mcpServers": {
    "swift-complexity": {
      "command": "SwiftComplexityMCP"
    }
  }
}
```

See the [MCP guide](docs/user-guide/mcp.md) for the tools, Mint installation,
and the Claude Code plugin in `claude-plugin/`.

## Configuration

### Per-Type Thresholds

Assign different thresholds per nominal type (class/struct/enum/actor and
extensions) so each layer or feature gets its own complexity budget. Create a
`.swift-complexity.yml` (auto-discovered in the current directory, or pass
`--config <path>`):

```yaml
# .swift-complexity.yml
defaultThreshold: 10            # Fallback for types matching no rule (optional)
rules:
  - prefix: Toilet              # Feature grouping (type name prefix)
    threshold: 12
  - suffix: Repository          # Layer grouping (type name suffix)
    threshold: 5
  - suffix: UseCase
    threshold: 15
```

Among all matching rules the strictest (lowest) wins. The same file drives the
CLI, CI, and the Xcode plugin. See the
[Usage Guide](docs/user-guide/usage.md#per-type-complexity-thresholds) for the
full resolution rules.

### Inline Suppression

Exempt a single, reviewed function or type from threshold checks with a comment
directly above its declaration:

```swift
// swift-complexity:disable
func parseLegacyFormat(_ input: String) -> Document { ... }

// swift-complexity:disable cognitive
func stateMachine(_ event: Event) { ... }  // cyclomatic is still checked

// swift-complexity:disable lcom4
class LegacyOrderManager { ... }  // member functions are still checked
```

Suppressed values are still computed and shown in every output format; only
the threshold judgment is skipped. `--report-suppressions` prints every
suppressed function and type to stderr. See the
[usage guide](docs/user-guide/usage.md#suppressing-specific-violations) for the
full syntax.

### Adopting a Threshold on Existing Code

With `--baseline`, a run fails only on violations that are new or worse than an
earlier report:

```bash
swift-complexity Sources --recursive --format json > baseline.json
swift-complexity Sources --recursive --threshold 10 --baseline baseline.json
```

See [Comparing Against a Baseline](docs/user-guide/baseline.md).

## Documentation

- **[Usage Guide](docs/user-guide/usage.md)**: Every option, thresholds, suppression, exit codes
- **[Installation Guide](docs/user-guide/installation.md)**: Homebrew, release binaries, source builds, Linux
- **[Complexity Metrics](docs/user-guide/complexity-metrics.md)**: How cyclomatic and cognitive complexity are counted
- **[LCOM4 Class Cohesion](docs/user-guide/lcom4.md)**: What counts as a method and how groups form
- **[Type Coupling Metrics](docs/user-guide/coupling-metrics.md)**: Fan-in, fan-out, instability, and the hotspot ranking
- **[Output Formats](docs/user-guide/output-formats.md)**: Text, JSON, XML, Xcode diagnostics, and SARIF format specifications
- **[Comparing Against a Baseline](docs/user-guide/baseline.md)**: Fail only on violations that are new or worse than an earlier report
- **[CRAP Score](docs/user-guide/crap-score.md)**: Combine complexity with xccov or llvm-cov coverage per function
- **[CI Integration](docs/user-guide/ci-integration.md)**: GitHub Action and Code Scanning setup
- **[Xcode Build Tool Plugin](docs/user-guide/xcode-plugin.md)**: In-editor diagnostics on every build
- **[MCP Server and Claude Plugin](docs/user-guide/mcp.md)**: Analysis tools for LLM agents
- **[Changelog](CHANGELOG.md)**: Notes for each release

## Web Interface

[swift-complexity.fummicc1.dev](https://swift-complexity.fummicc1.dev) analyzes
pasted Swift code in the browser.

![Web Interface](docs/imgs/website.png)

It is a debugging aid for the metrics that can be computed from source text
alone: cyclomatic and cognitive complexity, inline suppression, and every CLI
output format via the API. LCOM4, type coupling, `.swift-complexity.yml` and
the Xcode and CI integrations are available only through the CLI. See
[debug-website/README.md](debug-website/README.md#-scope) for the full scope.

## Using the Library

The package has four products:

- **SwiftComplexityCore**: Core analysis library (macOS 14+, iOS 16+, Linux). Add `traits: ["IndexStore"]` to your `.package(...)` declaration to include LCOM4 and coupling analysis
- **SwiftComplexityCLI**: Command-line interface
- **SwiftComplexityMCP**: MCP server for LLM agent integration
- **SwiftComplexityPlugin**: Xcode Build Tool Plugin

## Requirements

- Swift 6.2+
- macOS 14+ or Linux for the CLI; the library also supports iOS 16+
- For LCOM4 and coupling: a project that builds with `swift build`, and its
  index store (`.build/out` with Swift 6.4 or later, `.build/debug/index/store`
  before that). On macOS the Xcode toolchain is
  auto-detected; on Linux pass `--toolchain-path`. A source build needs
  `--traits IndexStore`; see the
  [Installation Guide](docs/user-guide/installation.md#build-from-source)

## Contributing

Issues and pull requests are welcome. The
[Development Guide](docs/development/DEVELOPMENT.md) covers setup, tests, and
formatting.

## License

[MIT License](LICENSE)
