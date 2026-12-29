# Output Formats

swift-complexity supports five output formats for different use cases.

## Text Format (Default)

Human-readable table format for terminal display.

### Example Output

```text
File: /path/to/Sources/Calculator.swift
| Function/Method      | Cyclomatic | Cognitive  |
+----------------------+------------+------------+
| calculateTotal       | 5          | 7          |
| validateInput        | 3          | 4          |
| processData          | 8          | 12         |
+----------------------+------------+------------+
Total: 3 functions, Average Cyclomatic: 5.3, Average Cognitive: 7.7

File: /path/to/Sources/Validator.swift
| Function/Method      | Cyclomatic | Cognitive  |
+----------------------+------------+------------+
| validate             | 2          | 3          |
| sanitize             | 4          | 5          |
+----------------------+------------+------------+
Total: 2 functions, Average Cyclomatic: 3.0, Average Cognitive: 4.0
```

The values in this document's examples are illustrative. File paths are printed
as absolute paths in the text, JSON, XML and Xcode formats.

With a threshold, the table lists only the functions that reach it and does not
show the threshold or which metric reached it; the `xcode` and `sarif` formats
do.

### Usage

```bash
swift-complexity Sources --format text
# or simply (text is default)
swift-complexity Sources
```

## JSON Format

Structured data format for tool integration and programmatic processing.

### Schema

```json
{
  "toolVersion": "string",
  "files": [
    {
      "filePath": "string",
      "functions": [
        {
          "name": "string",
          "signature": "string", 
          "cyclomaticComplexity": "number",
          "cognitiveComplexity": "number",
          "location": {
            "line": "number",
            "column": "number"
          },
          "endLocation": {
            "line": "number",
            "column": "number"
          },
          "enclosingTypeName": "string, absent for free functions",
          "suppressedMetrics": ["string, absent unless suppressed"],
          "contributions": "object, present only with --explain (see below)"
        }
      ],
      "summary": {
        "totalFunctions": "number",
        "averageCyclomaticComplexity": "number",
        "averageCognitiveComplexity": "number",
        "maxCyclomaticComplexity": "number",
        "maxCognitiveComplexity": "number",
        "totalCyclomaticComplexity": "number",
        "totalCognitiveComplexity": "number"
      }
    }
  ]
}
```

With `--explain`, each function carries a `contributions` object. Each entry
is one construct that added to the value. `points` includes `nesting`, which
only cognitive entries have:

```json
{
  "contributions": {
    "cyclomatic": [
      { "construct": "for", "points": 1, "location": { "line": 2, "column": 5 } }
    ],
    "cognitive": [
      { "construct": "for", "points": 1, "nesting": 0, "location": { "line": 2, "column": 5 } },
      { "construct": "if", "points": 2, "nesting": 1, "location": { "line": 3, "column": 9 } }
    ]
  }
}
```

`construct` is one of `if`, `else if`, `else`, `guard`, `for`, `where`,
`while`, `repeat`, `switch`, `case`, `catch`, `?:`, `&&`, `||`, `??`. The
cognitive points add up to `cognitiveComplexity`; the cyclomatic points add up
to `cyclomaticComplexity` minus 1.

With `--explain` and `--lcom4`, each entry of `classCohesions` whose `lcom4`
is 2 or more carries a `groups` array, largest group first. The array has
as many groups as the value of `lcom4`, and `methods` and `properties` are
sorted by name:

```json
{
  "name": "ReportService",
  "lcom4": 2,
  "groups": [
    { "methods": ["export(to:)", "render()"], "properties": ["formatter", "template"] },
    { "methods": ["load(id:)"], "properties": ["store"] }
  ]
}
```

`column` counts UTF-8 bytes from the start of the line, starting at 1, like
the function's own `location`. On a line with non-ASCII characters before the
construct, it is larger than the column an editor shows.

### Example Output

```json
{
  "files": [
    {
      "filePath": "/path/to/Sources/Calculator.swift",
      "functions": [
        {
          "name": "calculateTotal",
          "signature": "func calculateTotal(items: [Item]) -> Double",
          "cyclomaticComplexity": 5,
          "cognitiveComplexity": 7,
          "location": {
            "line": 15,
            "column": 5
          },
          "endLocation": {
            "line": 28,
            "column": 6
          }
        },
        {
          "name": "validateInput",
          "signature": "func validateInput(_ input: String) -> Bool",
          "cyclomaticComplexity": 3,
          "cognitiveComplexity": 4,
          "location": {
            "line": 32,
            "column": 5
          },
          "endLocation": {
            "line": 41,
            "column": 6
          }
        }
      ],
      "summary": {
        "totalFunctions": 2,
        "averageCyclomaticComplexity": 4.0,
        "averageCognitiveComplexity": 5.5,
        "maxCyclomaticComplexity": 5,
        "maxCognitiveComplexity": 7,
        "totalCyclomaticComplexity": 8,
        "totalCognitiveComplexity": 11
      }
    }
  ]
}
```

`location` is where the declaration starts (its `func`, `init`, `subscript`,
or accessor keyword, or a computed property's name). `endLocation` is the
position just past the declaration's closing brace; together they give the
function's line range, for example to map coverage data onto functions. Both
are 1-based. `endLocation` is optional: results encoded before it existed
decode without it.

With `--lcom4`, each file additionally carries `classCohesions` and
`cohesionSummary`; with `--coupling`, `typeCouplings` (name, kind, `fanIn`,
`fanOut`, optional `instability`, location) and `couplingSummary`. All of
these keys are absent when their analysis is disabled, keeping the schema
backward compatible.

`toolVersion` is the version that wrote the report (from 1.9.0). From the same
version, object keys are sorted and `suppressedMetrics` is listed in name
order, so two reports of the same code are byte-identical. The report is
printed as a single line; the examples here are formatted for reading.

With `--baseline`, `files` holds only the new and worsened functions and a
top-level `baselineComparison` is added. `regressions` has one entry per
metric, so a function with two changed metrics appears twice. `baselineValue`
is absent when the function is not in the baseline. The example leaves out
`files` and `toolVersion`. See [Comparing Against a Baseline](baseline.md).

```json
{
  "baselineComparison": {
    "newCount": 1,
    "regressions": [
      {
        "enclosingTypeName": "Exporter",
        "filePath": "/path/to/Sources/Exporter.swift",
        "kind": "new",
        "line": 2,
        "metric": "cyclomatic",
        "name": "export",
        "signature": "func export(flags: [Bool])  -> Int",
        "value": 16
      },
      {
        "baselineValue": 18,
        "enclosingTypeName": "Parser",
        "filePath": "/path/to/Sources/Parser.swift",
        "kind": "worsened",
        "line": 2,
        "metric": "cyclomatic",
        "name": "parse",
        "signature": "func parse(flags: [Bool])  -> Int",
        "value": 23
      }
    ],
    "toleratedCount": 1,
    "worsenedCount": 1
  }
}
```

`kind` is `new` or `worsened`. The counts are per function: a function with
any new metric counts as new, otherwise as worsened. `toleratedCount` is the
number of functions that reach the threshold without being new or worse.

### Usage

```bash
swift-complexity Sources --format json > complexity-report.json
```

### Integration Examples

**JavaScript/Node.js**:

```javascript
const fs = require('fs');
const report = JSON.parse(fs.readFileSync('complexity-report.json'));

report.files.forEach(file => {
  console.log(`File: ${file.filePath}`);
  console.log(`Average Complexity: ${file.summary.averageCyclomaticComplexity}`);
});
```

**Python**:

```python
import json

with open('complexity-report.json') as f:
    report = json.load(f)

for file in report['files']:
    high_complexity = [f for f in file['functions'] 
                      if f['cyclomaticComplexity'] > 10]
    if high_complexity:
        print(f"High complexity functions in {file['filePath']}:")
        for func in high_complexity:
            print(f"  {func['name']}: {func['cyclomaticComplexity']}")
```

## XML Format

Structured XML format for reporting tools.

### Schema

```xml
<?xml version="1.0" encoding="UTF-8"?>
<complexity-report>
  <file path="string">
    <function name="string" signature="string" line="number" column="number" end-line="number" end-column="number">
      <cyclomatic-complexity>number</cyclomatic-complexity>
      <cognitive-complexity>number</cognitive-complexity>
    </function>
    <summary>
      <total-functions>number</total-functions>
      <average-cyclomatic-complexity>number</average-cyclomatic-complexity>
      <average-cognitive-complexity>number</average-cognitive-complexity>
      <max-cyclomatic-complexity>number</max-cyclomatic-complexity>
      <max-cognitive-complexity>number</max-cognitive-complexity>
    </summary>
  </file>
</complexity-report>
```

With `--explain`, each `<function>` also contains a `<contributions>` element:

```xml
<contributions>
  <cyclomatic>
    <contribution construct="for" line="2" column="5" points="1"/>
  </cyclomatic>
  <cognitive>
    <contribution construct="if" line="3" column="9" points="2" nesting="1"/>
  </cognitive>
</contributions>
```

`&&` appears as `construct="&amp;&amp;"`.

With `--explain` and `--lcom4`, each `<class>` whose LCOM4 is 2 or more also
contains a `<groups>` element:

```xml
<groups>
  <group>
    <method>export(to:)</method>
    <method>render()</method>
    <property>formatter</property>
    <property>template</property>
  </group>
  <group>
    <method>load(id:)</method>
    <property>store</property>
  </group>
</groups>
```

With `--baseline`, the report ends with a `<baseline-comparison>` element
holding the same counts and entries as the JSON `baselineComparison`.
`baseline-value` is absent when the function is not in the baseline:

```xml
<baseline-comparison new="1" worsened="1" tolerated="1">
  <regression file="/path/to/Sources/Exporter.swift" name="export" line="2" metric="cyclomatic" value="16" kind="new"/>
  <regression file="/path/to/Sources/Parser.swift" name="parse" line="2" metric="cyclomatic" value="23" baseline-value="18" kind="worsened"/>
</baseline-comparison>
```

### Example Output

```xml
<?xml version="1.0" encoding="UTF-8"?>
<complexity-report>
  <file path="/path/to/Sources/Calculator.swift">
    <function name="calculateTotal"
              signature="func calculateTotal(items: [Item]) -> Double"
              line="15" column="5" end-line="28" end-column="6">
      <cyclomatic-complexity>5</cyclomatic-complexity>
      <cognitive-complexity>7</cognitive-complexity>
    </function>
    <function name="validateInput"
              signature="func validateInput(_ input: String) -> Bool" 
              line="32" column="5" end-line="41" end-column="6">
      <cyclomatic-complexity>3</cyclomatic-complexity>
      <cognitive-complexity>4</cognitive-complexity>
    </function>
    <summary>
      <total-functions>2</total-functions>
      <average-cyclomatic-complexity>4.0</average-cyclomatic-complexity>
      <average-cognitive-complexity>5.5</average-cognitive-complexity>
      <max-cyclomatic-complexity>5</max-cyclomatic-complexity>
      <max-cognitive-complexity>7</max-cognitive-complexity>
    </summary>
  </file>
</complexity-report>
```

### Usage

```bash
swift-complexity Sources --format xml > complexity-report.xml
```

### Integration Examples

**XSLT Transformation**:

```xsl
<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <html>
      <body>
        <h1>Complexity Report</h1>
        <xsl:for-each select="complexity-report/file">
          <h2><xsl:value-of select="@path"/></h2>
          <table border="1">
            <tr><th>Function</th><th>Cyclomatic</th><th>Cognitive</th></tr>
            <xsl:for-each select="function">
              <tr>
                <td><xsl:value-of select="@name"/></td>
                <td><xsl:value-of select="cyclomatic-complexity"/></td>
                <td><xsl:value-of select="cognitive-complexity"/></td>
              </tr>
            </xsl:for-each>
          </table>
        </xsl:for-each>
      </body>
    </html>
  </xsl:template>
</xsl:stylesheet>
```

## Xcode Diagnostics Format

Emits `file:line:column: severity: message` lines that Xcode picks up as inline
warnings and errors. A function that reaches the threshold produces a
`warning`, and one above twice the threshold produces an `error`. With
`--lcom4`, a type with an LCOM4 of 3 or more produces a `warning`, and 5 or
more an `error`.

### Example Output

```text
/path/to/Sources/MyFile.swift:45:1: error: Function 'complexFunction' has high complexity (Cyclomatic: 15, Cognitive: 23, Threshold: 10)
/path/to/Sources/MyFile.swift:89:1: warning: Function 'anotherFunction' has high complexity (Cyclomatic: 12, Cognitive: 18, Threshold: 10)
```

With `--baseline`, only new and worsened functions produce a diagnostic, and
the recorded values follow the message. The severity then depends only on the
metrics that are new or worse:

```text
/path/to/Sources/Exporter.swift:2:5: warning: Function 'export' has high complexity (Cyclomatic: 16, Cognitive: 15, Threshold: 15) [baseline: cyclomatic new, cognitive new]
/path/to/Sources/Parser.swift:2:5: warning: Function 'parse' has high complexity (Cyclomatic: 23, Cognitive: 22, Threshold: 15) [baseline: cyclomatic 18 → 23, cognitive 17 → 22]
```

### Usage

```bash
swift-complexity Sources --format xcode --threshold 10
```

## SARIF Format

[SARIF 2.1.0](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html)
(Static Analysis Results Interchange Format) is the standard interchange format
consumed by GitHub Code Scanning and many other analysis platforms.

Each metric violation becomes one SARIF result:

| Rule ID | Trigger | Level |
|---------|---------|-------|
| `cyclomatic_complexity` | Cyclomatic complexity >= threshold | `warning`, `error` at 2x threshold |
| `cognitive_complexity` | Cognitive complexity >= threshold | `warning`, `error` at 2x threshold |
| `lcom4_cohesion` | LCOM4 >= 3 (low cohesion) | `warning`, `error` at LCOM4 >= 5 |
| `type_fan_out` | Fan-out >= `coupling.fanOut` (config) | `warning`, `error` at 2x threshold |
| `type_fan_in` | Fan-in >= `coupling.fanIn` (config) | `warning`, `error` at 2x threshold |

Coupling rules fire only when `--coupling` runs with coupling thresholds
configured in `.swift-complexity.yml`; without them coupling stays
report-only. See [Type Coupling Metrics](coupling-metrics.md).

Complexity and coupling violations use the same `>=` semantics as the exit-code
check, so any `cyclomatic_complexity`, `cognitive_complexity`, `type_fan_out` or
`type_fan_in` result coincides with exit code 1. `lcom4_cohesion` is the
exception: it is reported here but never changes the exit code.

> **Note**: A threshold is required (via `--threshold` or a config file) for
> complexity results to be reported. Without one, the report is empty and a
> warning is printed to stderr.

File paths are emitted relative to the current working directory, so run the
tool from your repository root for GitHub-compatible URIs.

With `--baseline`, complexity results are emitted only for new and worsened
metrics, and the message names the recorded value: `(threshold: 15, baseline:
18)`, or `(threshold: 15, not in baseline)`. LCOM4 and coupling results are
unaffected.

### Example Output

```json
{
  "$schema" : "https://json.schemastore.org/sarif-2.1.0.json",
  "version" : "2.1.0",
  "runs" : [
    {
      "tool" : {
        "driver" : {
          "name" : "swift-complexity",
          "version" : "1.2.1",
          "informationUri" : "https://github.com/fummicc1/swift-complexity",
          "rules" : [...]
        }
      },
      "results" : [
        {
          "ruleId" : "cognitive_complexity",
          "level" : "warning",
          "message" : {
            "text" : "Function 'processData' has cognitive complexity 12 (threshold: 10)"
          },
          "locations" : [
            {
              "physicalLocation" : {
                "artifactLocation" : { "uri" : "Sources/Calculator.swift" },
                "region" : { "startLine" : 42, "startColumn" : 5 }
              }
            }
          ]
        }
      ]
    }
  ]
}
```

### Usage

```bash
swift-complexity Sources --format sarif --threshold 10 --recursive > swift-complexity.sarif
```

### GitHub Code Scanning Integration

Upload the report in a GitHub Actions workflow to see violations as pull
request annotations and in the repository's Security tab:

```yaml
- name: Analyze complexity
  run: swift-complexity Sources --format sarif --threshold 10 --recursive > swift-complexity.sarif

- name: Upload SARIF
  uses: github/codeql-action/upload-sarif@v3
  if: always()
  with:
    sarif_file: swift-complexity.sarif
```

`if: always()` ensures the report is uploaded even when the analysis step fails
the build via exit code 1.

## Choosing the Right Format

| Format | Use Case | Best For |
|--------|----------|----------|
| **Text** | Terminal display, quick review | Developers, manual inspection |
| **JSON** | Tool integration, scripts | CI/CD, analysis tools, dashboards |
| **XML** | Reporting tools, XSLT | Report generation |
| **Xcode** | In-editor diagnostics | Xcode users, build tool plugins |
| **SARIF** | Code scanning platforms | GitHub Code Scanning, PR annotations |
