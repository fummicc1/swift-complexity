# Comparing Against a Baseline

`--threshold` fails a run when any function reaches the threshold. On code
that already has such functions, the first run fails on all of them at once.
`--baseline` narrows the check to what changed: it takes an earlier JSON
report, and the run fails only on violations that are new or worse than that
report. The option is available from 1.9.0.

```bash
swift-complexity Sources --recursive --format json > baseline.json
swift-complexity Sources --recursive --threshold 15 --baseline baseline.json
```

## What Fails and What Passes

A function is judged only on the metrics that reach the threshold now. Each of
those metrics is compared with the value in the baseline.

| Baseline | Now | Result |
| --- | --- | --- |
| 20 | 20 | passes: unchanged |
| 23 | 22 | passes: still a violation, but no worse |
| 18 | 23 | fails: worsened |
| 8 | 16 | fails: new, it crossed the threshold of 15 |
| not in the baseline | 16 | fails: new |
| 5 | 9 | passes: both below the threshold |

The threshold of the current run is applied to both values. The threshold
that was in effect when the baseline was created plays no part.

`--cyclomatic-only`, `--cognitive-only`, per-type thresholds from
`.swift-complexity.yml` and `// swift-complexity:disable` comments work as
they do without a baseline. LCOM4 and coupling are not compared; coupling
thresholds gate the run as before.

## Output

Only the new and worsened functions are listed, each with the value the
baseline recorded. The first line below is a summary, which goes to standard
error.

```text
baseline: 1 new, 1 worsened, 1 unchanged or improved (2 of 3 files matched)
File: /path/to/Sources/Exporter.swift
| Function/Method      | Cyclomatic | Cognitive  |
+----------------------+------------+------------+
| export               | 16         | 15         |
+----------------------+------------+------------+
Total: 1 functions, Average Cyclomatic: 16.0, Average Cognitive: 15.0

Compared with baseline:
  export (line 2): cyclomatic 16 (new)
  export (line 2): cognitive 15 (new)


File: /path/to/Sources/Parser.swift
| Function/Method      | Cyclomatic | Cognitive  |
+----------------------+------------+------------+
| parse                | 23         | 22         |
+----------------------+------------+------------+
Total: 1 functions, Average Cyclomatic: 23.0, Average Cognitive: 22.0

Compared with baseline:
  parse (line 2): cyclomatic 18 → 23 (worsened)
  parse (line 2): cognitive 17 → 22 (worsened)
```

A function that existed below the threshold and crossed it is shown as
`cognitive 8 → 12 (new, was below threshold)`.

The other formats carry the same information. See
[Output Formats](output-formats.md) for `json`, `xml`, `xcode` and `sarif`.

## Creating the Baseline

Create the baseline without `--threshold` and without `--baseline`:

- With `--threshold`, the report holds only the functions that reach it. The
  comparison still works, but a function that was below the threshold then is
  reported as `new` without its earlier value.
- With `--baseline`, the report holds only the new and worsened functions, so
  it is not a record of the code.

Use the same paths and options (`--recursive`, `--exclude`) for the baseline
and for the comparison.

## Two Ways to Use It

### Commit the baseline

Record the report once, commit it, and compare every run with it.

```bash
swift-complexity Sources --recursive --format json | jq -S . > .swift-complexity-baseline.json
git add .swift-complexity-baseline.json
```

```bash
swift-complexity Sources --recursive --threshold 15 \
  --baseline .swift-complexity-baseline.json
```

The report is a single line. `jq -S .` spreads it over many lines, so a
change to one function shows up as a small diff instead of replacing the
whole file. From 1.9.0 the tool writes the same output on every run over the
same code, so recording the baseline again for unchanged code produces no
diff.

A committed baseline does not follow improvements. After a function improves
from 30 to 20, the baseline still says 30, and a later rise to 25 passes.
Record the baseline again after an improvement so that later rises are
compared with the improved value.

### Compare with the base branch in CI

Create the baseline from the base branch in the same job. Nothing is
committed, and the baseline describes the base branch as it is when the job
runs. `actions/checkout` checks out the pull request merged into that branch,
so the two differ only by the pull request's changes.

```yaml
on: pull_request

jobs:
  complexity:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v5
        with:
          fetch-depth: 0

      - name: Install swift-complexity
        run: brew install fummicc1/tap/swift-complexity

      - name: Record the base branch
        env:
          BASE_REF: ${{ github.base_ref }}
        run: |
          git worktree add --detach ../base "origin/$BASE_REF"
          (cd ../base && swift-complexity Sources --recursive --format json) > base.json

      - name: Fail on new or worsened violations
        run: |
          swift-complexity Sources --recursive --threshold 15 --baseline base.json
```

The two checkouts are in different directories. The comparison still pairs
their files, because files are matched by the trailing part of their paths,
not by the full path. `github.base_ref` is set only for `pull_request`
events. The `fummicc1/swift-complexity` action has no baseline input yet, so
this workflow uses the plain CLI.

## How Functions Are Matched

1. **Files** are paired by how many trailing path components they share.
   `/ci/base/Sources/A/X.swift` and `/ci/head/Sources/A/X.swift` share three.
   A file is paired only when one candidate is the best match in both
   directions; otherwise it is treated as not in the baseline.
2. **Functions** in paired files are matched by enclosing type name and
   signature.
3. **A function that moved to another file** is matched when exactly one
   function with that type name and signature is unmatched on each side.
4. **Functions that share a file, type name and signature** (for example the
   same method declared in two constrained extensions of one type) cannot be
   told apart. They are compared by rank for each metric: the
   highest value now with the highest value in the baseline, and so on.

The summary line reports how many of the analyzed files were paired. If none
were, a warning says so, because every violation is then reported as new.

## Where the Result Can Be Wrong

The matching rules above cannot follow every change. These cases pass
although something got worse:

- **A rise after an improvement, when the committed baseline is older than
  the improvement.** See [Commit the baseline](#commit-the-baseline).
- **A function that replaced another.** If a function is deleted and a
  different function with the same type name and signature appears in another
  file, it is treated as the same function that moved. It passes when its
  values are no higher than the deleted one's.
- **Values swapped between functions that cannot be told apart.** Because
  such functions are compared per metric, a baseline of (cyclomatic 20,
  cognitive 3) and (5, 16) accepts (20, 16) and (5, 3).
- **Rises below the threshold.** 5 to 9 passes under a threshold of 15.

These cases fail although nothing got worse:

- **A renamed function is reported as new.** Changing a parameter label or
  type changes the signature too, with the same result.
- **Functions that cannot be told apart, in a renamed file, are reported as
  new.** A function with a unique type name and signature is still followed
  when its file is renamed.

To accept such a violation, record the baseline again or add a
`// swift-complexity:disable` comment.

## Baselines From Another Version

A report records the version that wrote it in `toolVersion`. When that differs
from the running version, a warning is printed and the comparison continues:

```text
Warning: baseline was created by swift-complexity 1.9.0 (this is 1.10.0). Values can differ for unchanged code; recreate the baseline if unexpected violations appear.
```

Reports from 1.8.0 and earlier have no `toolVersion` and can still be used as
a baseline; the warning then names `1.8.0 or earlier`. Counting rules change
in some releases (the changelog lists them under "Behavior changes"), which
can make unchanged functions look new or worsened. Recreate the baseline with
the new version in that case.

## Errors

| Message | Cause |
| --- | --- |
| `Error: --baseline requires a threshold (--threshold or a config file).` | Without a threshold nothing is a violation, so there is nothing to compare |
| `Error: Cannot read baseline file '<path>': ...` | The file does not exist or cannot be read |
| `Error: '<path>' is not swift-complexity JSON output. Create it with --format json.` | The file is not JSON, or is another format such as SARIF |

Each exits with code 1 before any file is analyzed.
