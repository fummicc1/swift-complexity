# CI Integration

Set up a complexity gate for your Swift project with the GitHub Action in
this repository. Violations are shown as inline pull request annotations
through GitHub Code Scanning.

## Quick Start (GitHub Actions)

Create `.github/workflows/complexity.yml` in your repository:

```yaml
name: Complexity

on:
  pull_request:

permissions:
  contents: read
  security-events: write  # required by upload-sarif

jobs:
  complexity:
    runs-on: ubuntu-22.04
    steps:
      - uses: actions/checkout@v5

      - name: Analyze complexity
        id: analysis
        uses: fummicc1/swift-complexity@v1
        with:
          paths: Sources
          threshold: "10"

      - name: Upload SARIF to Code Scanning
        uses: github/codeql-action/upload-sarif@v3
        if: always()  # upload even when the threshold gate fails the job
        with:
          sarif_file: ${{ steps.analysis.outputs.report-file }}
```

The check now fails while any function in the analyzed paths reaches the
threshold, whether or not the pull request touched it. Each violation appears
in the repository's Security tab, and as an inline annotation when it is on the
diff. To adopt the gate on existing code, start from a threshold your code
already passes, or suppress the known functions with
`// swift-complexity:disable`.

> **Note**: The `v1` tag tracks the latest stable `v1.x` release. Pin an
> exact tag (e.g. `fummicc1/swift-complexity@v1.2.0`) if you prefer fully
> reproducible workflows. The action requires `v1.2.0` or later — earlier
> releases do not contain `action.yml`.

## Action Inputs

| Input | Default | Description |
| ----- | ------- | ----------- |
| `version` | `latest` | swift-complexity release to use (e.g. `1.2.0`), or `latest` |
| `paths` | `Sources` | Space-separated files/directories to analyze |
| `format` | `sarif` | Output format: `text`, `json`, `xml`, `xcode`, or `sarif` |
| `output-file` | `swift-complexity.sarif` | File the report is written to |
| `threshold` | `10` | Passed as `--threshold`; empty string omits it |
| `config` | (none) | Path to a `.swift-complexity.yml` threshold config |
| `fail-on-threshold` | `true` | Fail the step on exit code 1 (threshold reached, or a failed run) |
| `extra-args` | (none) | Additional CLI arguments, e.g. `--exclude Tests` |
| `github-token` | `${{ github.token }}` | Used to resolve `latest` via the GitHub API |

### Outputs

| Output | Description |
| ------ | ----------- |
| `report-file` | Path to the generated report |

## Notes and Pitfalls

- **A threshold is required for SARIF results.** Without `threshold` or a
  config file, the SARIF report contains no results (this mirrors the CLI's
  exit-code behavior). The action defaults to `10` so this works out of the
  box; pass an empty `threshold` only when your thresholds come from a
  `.swift-complexity.yml` config.
- **`fail-on-threshold: "false"` ignores exit code 1** so the workflow can
  continue, for report-only setups. The CLI also returns 1 when the run itself
  fails (a path that does not exist, an unreadable config file), so this
  setting hides those failures too, and with the default `"true"` they are
  reported as "threshold exceeded". Check the step log when the report is
  empty. Other non-zero exit codes always fail the step.
- **`if: always()` on the upload step** ensures the SARIF report reaches
  Code Scanning even when the analysis step fails the build.
- **Runner support**: macOS (arm64, x86_64) and Linux (x86_64, arm64). Linux
  arm64 binaries are published from 1.6.0.
- **Index-backed analyses (`--lcom4`, `--coupling`) do not work through the
  action's zero-toolchain path**: they need the index store that only a
  build of your package produces, and the action runs on bare runners
  without building anything. To use them in CI, run the plain CLI in a job
  that executes `swift build` first (see below), passing
  `--index-store-path .build/debug/index/store`, or `.build/out` with Swift
  6.4 or later. The CLI itself must carry
  the `IndexStore` trait: Homebrew and release binaries do; a from-source
  build needs `swift build --traits IndexStore`.
- Per-type thresholds and inline suppression comments work in CI exactly as
  they do locally — see the [Usage Guide](usage.md) for details.
- **The action fails on every function at or above the threshold**, including
  ones a pull request did not touch. To fail only on violations a change adds
  or makes worse, run the plain CLI with `--baseline`; the action has no input
  for it yet. See
  [Compare with the base branch in CI](baseline.md#compare-with-the-base-branch-in-ci).

## Without the Action (plain CLI)

If you prefer managing the binary yourself (or use a different CI system),
install via Homebrew or download a release binary directly:

```yaml
jobs:
  complexity:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v5

      - name: Install swift-complexity
        run: brew install fummicc1/tap/swift-complexity

      - name: Analyze
        run: |
          swift-complexity Sources --recursive \
            --format sarif --threshold 10 > swift-complexity.sarif

      - uses: github/codeql-action/upload-sarif@v3
        if: always()
        with:
          sarif_file: swift-complexity.sarif
```

The tool exits with code 1 when any function reaches its threshold, which
fails the job — the same gate the action provides.
