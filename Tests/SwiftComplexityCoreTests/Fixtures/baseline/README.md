# Fixtures for the baseline comparison tests

- `legacy_violations.swift`: three functions at or above a threshold of 15 and
  two below it. The expected values are listed at the top of the file.
- `v1_7_0_output.json`: what the released 1.7.0 binary prints for that file
  with `--format json`. It proves that a baseline written before the
  `toolVersion` key existed still decodes.

`v1_7_0_output.json` must come from a 1.7.0 build, never from the current
code. Only two things were changed after generating it: `filePath` was
replaced with `/fixture/legacy_violations.swift`, and the object keys were
sorted.

```bash
git worktree add --detach ../sc-1.7.0 v1.7.0
(cd ../sc-1.7.0 && swift build -c release --product SwiftComplexityCLI)
```
