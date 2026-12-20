import Foundation
import Testing

@testable import SwiftComplexityCore

@Suite("Baseline comparison in output formats", .tags(.unit, .formatters))
struct BaselineOutputTests {

    private let path = "/r/Sources/Parser.swift"

    private let configuration = ThresholdConfiguration(
        defaultThreshold: 15, rules: [ThresholdRule(suffix: "ViewModel", threshold: 10)])

    private func function(
        _ name: String, type: String = "Parser", cyclomatic: Int, cognitive: Int, line: Int,
        contributions: ComplexityBreakdown? = nil
    ) -> FunctionComplexity {
        FunctionComplexity(
            name: name, signature: "func \(name)()",
            cyclomaticComplexity: cyclomatic, cognitiveComplexity: cognitive,
            location: SourceLocation(line: line, column: 5),
            enclosingTypeName: type, contributions: contributions)
    }

    /// parse worsened (cyclomatic 18 → 23), render is new without a recorded
    /// value, layout crossed its per-type threshold of 10 (cognitive 8 → 12),
    /// and stable is an unchanged violation.
    private var current: [ComplexityResult] {
        [
            ComplexityResult(
                filePath: path,
                functions: [
                    function("parse", cyclomatic: 23, cognitive: 12, line: 42),
                    function("render", cyclomatic: 4, cognitive: 16, line: 80),
                    function(
                        "layout", type: "ListViewModel", cyclomatic: 3, cognitive: 12, line: 120),
                    function("stable", cyclomatic: 20, cognitive: 5, line: 200),
                ])
        ]
    }

    private var recorded: [ComplexityResult] {
        [
            ComplexityResult(
                filePath: path,
                functions: [
                    function("parse", cyclomatic: 18, cognitive: 12, line: 40),
                    function(
                        "layout", type: "ListViewModel", cyclomatic: 3, cognitive: 8, line: 90),
                    function("stable", cyclomatic: 20, cognitive: 5, line: 150),
                ])
        ]
    }

    private func options(
        current: [ComplexityResult], recorded: [ComplexityResult], compared: Bool = true
    ) -> OutputOptions {
        let comparison = BaselineComparator.compare(
            current: current,
            baseline: BaselineFile(toolVersion: nil, results: recorded),
            configuration: configuration, fallbackThreshold: nil)
        return OutputOptions(
            thresholdConfiguration: configuration,
            baselineComparison: compared ? comparison : nil)
    }

    private func output(_ format: OutputFormat, compared: Bool = true) -> String {
        OutputFormatter().format(
            results: current, format: format,
            options: options(current: current, recorded: recorded, compared: compared))
    }

    private func jsonObject(_ output: String) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: Data(output.utf8))
        return try #require(object as? [String: Any])
    }

    // MARK: - text

    @Test("text lists each new or worsened metric with its recorded value")
    func textSection() {
        let text = output(.text)
        #expect(
            text.contains(
                """
                Compared with baseline:
                  parse (line 42): cyclomatic 18 → 23 (worsened)
                  render (line 80): cognitive 16 (new)
                  layout (line 120): cognitive 8 → 12 (new, was below threshold)
                """))
        #expect(!text.contains("stable (line 200)"))
    }

    @Test("text without a comparison is unchanged")
    func textWithoutComparison() {
        let without = output(.text, compared: false)
        #expect(!without.contains("Compared with baseline:"))
        #expect(
            without
                == OutputFormatter().format(
                    results: current, format: .text,
                    options: OutputOptions(thresholdConfiguration: configuration)))
    }

    @Test("--explain marks the threshold only on new or worsened metrics")
    func explainNotes() {
        let breakdown = ComplexityBreakdown(cyclomatic: [], cognitive: [])
        let results = [
            ComplexityResult(
                filePath: path,
                functions: [
                    function(
                        "both", cyclomatic: 23, cognitive: 16, line: 1, contributions: breakdown)
                ])
        ]
        let baseline = [
            ComplexityResult(
                filePath: path,
                functions: [function("both", cyclomatic: 18, cognitive: 16, line: 1)])
        ]

        let compared = OutputFormatter().format(
            results: results, format: .text, options: options(current: results, recorded: baseline))
        #expect(compared.contains("cyclomatic 23, 1 is the base value (threshold 15 reached)"))
        #expect(compared.contains("cognitive 16, 0 from nesting\n"))

        let plain = OutputFormatter().format(
            results: results, format: .text,
            options: OutputOptions(thresholdConfiguration: configuration))
        #expect(plain.contains("cognitive 16, 0 from nesting (threshold 15 reached)"))
    }

    // MARK: - xcode

    @Test("xcode appends the recorded values and keeps the message")
    func xcodeDiagnostics() {
        let lines = output(.xcode).split(separator: "\n").map(String.init)
        #expect(
            lines == [
                "\(path):42:5: warning: Function 'parse' has high complexity "
                    + "(Cyclomatic: 23, Cognitive: 12, Threshold: 15) [baseline: cyclomatic 18 → 23]",
                "\(path):80:5: warning: Function 'render' has high complexity "
                    + "(Cyclomatic: 4, Cognitive: 16, Threshold: 15) [baseline: cognitive new]",
                "\(path):120:5: warning: Function 'layout' has high complexity "
                    + "(Cyclomatic: 3, Cognitive: 12, Threshold: 10) [baseline: cognitive 8 → 12]",
            ])
    }

    @Test("xcode without a comparison is unchanged")
    func xcodeWithoutComparison() {
        let lines = output(.xcode, compared: false).split(separator: "\n").map(String.init)
        #expect(lines.count == 4)
        #expect(lines.allSatisfy { !$0.contains("[baseline:") })
        #expect(
            lines.first
                == "\(path):42:5: warning: Function 'parse' has high complexity "
                + "(Cyclomatic: 23, Cognitive: 12, Threshold: 15)")
    }

    @Test("xcode severity follows only the new or worsened metrics")
    func xcodeSeverity() {
        let results = [
            ComplexityResult(
                filePath: path, functions: [function("big", cyclomatic: 40, cognitive: 17, line: 1)]
            )
        ]
        let baseline = [
            ComplexityResult(
                filePath: path, functions: [function("big", cyclomatic: 40, cognitive: 16, line: 1)]
            )
        ]

        let compared = OutputFormatter().format(
            results: results, format: .xcode, options: options(current: results, recorded: baseline)
        )
        #expect(compared.split(separator: "\n").count == 1)
        #expect(compared.contains(": warning: Function 'big'"))
        #expect(compared.contains("[baseline: cognitive 16 → 17]"))

        let plain = OutputFormatter().format(
            results: results, format: .xcode,
            options: OutputOptions(thresholdConfiguration: configuration))
        #expect(plain.contains(": error: Function 'big'"))
    }

    // MARK: - sarif

    private func sarifMessages(_ output: String) throws -> [String] {
        let root = try jsonObject(output)
        let runs = try #require(root["runs"] as? [[String: Any]])
        let results = try #require(runs.first?["results"] as? [[String: Any]])
        return results.compactMap { ($0["message"] as? [String: Any])?["text"] as? String }
    }

    @Test("sarif reports only new or worsened metrics with the recorded value")
    func sarifResults() throws {
        #expect(
            try sarifMessages(output(.sarif)) == [
                "Function 'parse' has cyclomatic complexity 23 (threshold: 15, baseline: 18)",
                "Function 'render' has cognitive complexity 16 (threshold: 15, not in baseline)",
                "Function 'layout' has cognitive complexity 12 (threshold: 10, baseline: 8)",
            ])
    }

    @Test("sarif without a comparison is unchanged")
    func sarifWithoutComparison() throws {
        #expect(
            try sarifMessages(output(.sarif, compared: false)) == [
                "Function 'parse' has cyclomatic complexity 23 (threshold: 15)",
                "Function 'render' has cognitive complexity 16 (threshold: 15)",
                "Function 'layout' has cognitive complexity 12 (threshold: 10)",
                "Function 'stable' has cyclomatic complexity 20 (threshold: 15)",
            ])
    }

    // MARK: - json

    @Test("json carries counts and one regression per metric")
    func jsonComparison() throws {
        let root = try jsonObject(output(.json))
        #expect(Set(root.keys) == ["baselineComparison", "files", "toolVersion"])

        let comparison = try #require(root["baselineComparison"] as? [String: Any])
        #expect(comparison["newCount"] as? Int == 2)
        #expect(comparison["worsenedCount"] as? Int == 1)
        #expect(comparison["toleratedCount"] as? Int == 1)

        let regressions = try #require(comparison["regressions"] as? [[String: Any]])
        #expect(regressions.count == 3)

        let parse = try #require(regressions.first)
        #expect(
            Set(parse.keys) == [
                "baselineValue", "enclosingTypeName", "filePath", "kind", "line", "metric", "name",
                "signature", "value",
            ])
        #expect(parse["name"] as? String == "parse")
        #expect(parse["kind"] as? String == "worsened")
        #expect(parse["metric"] as? String == "cyclomatic")
        #expect(parse["value"] as? Int == 23)
        #expect(parse["baselineValue"] as? Int == 18)
        #expect(parse["line"] as? Int == 42)
        #expect(parse["filePath"] as? String == path)
        #expect(parse["enclosingTypeName"] as? String == "Parser")

        let render = regressions[1]
        #expect(render["kind"] as? String == "new")
        #expect(render["baselineValue"] == nil)

        let layout = regressions[2]
        #expect(layout["kind"] as? String == "new")
        #expect(layout["baselineValue"] as? Int == 8)
    }

    @Test("json with a comparison is stable and still reads back as a baseline")
    func jsonComparisonRoundTrip() throws {
        let outputs = (0..<20).map { _ in output(.json) }
        #expect(Set(outputs).count == 1)
        #expect(outputs[0].hasPrefix("{\"baselineComparison\":"))

        let baseline = try BaselineFile.decode(from: Data(outputs[0].utf8))
        #expect(baseline.files.first?.functions.count == 4)
    }

    // MARK: - xml

    @Test("xml carries counts and one regression per metric")
    func xmlComparison() {
        let xml = output(.xml)
        #expect(xml.contains("  <baseline-comparison new=\"2\" worsened=\"1\" tolerated=\"1\">\n"))
        #expect(
            xml.contains(
                "    <regression file=\"\(path)\" name=\"parse\" line=\"42\" metric=\"cyclomatic\" "
                    + "value=\"23\" baseline-value=\"18\" kind=\"worsened\"/>\n"))
        #expect(
            xml.contains(
                "    <regression file=\"\(path)\" name=\"render\" line=\"80\" metric=\"cognitive\" "
                    + "value=\"16\" kind=\"new\"/>\n"))
        #expect(
            xml.contains(
                "    <regression file=\"\(path)\" name=\"layout\" line=\"120\" metric=\"cognitive\" "
                    + "value=\"12\" baseline-value=\"8\" kind=\"new\"/>\n"))
        #expect(xml.components(separatedBy: "<regression ").count == 4)
        #expect(xml.hasSuffix("  </baseline-comparison>\n</complexity-report>\n"))
    }

    @Test("xml without a comparison is unchanged")
    func xmlWithoutComparison() {
        let without = output(.xml, compared: false)
        #expect(!without.contains("baseline-comparison"))
        #expect(
            without
                == OutputFormatter().format(
                    results: current, format: .xml,
                    options: OutputOptions(thresholdConfiguration: configuration)))
    }

    @Test("xml escapes names taken from the analyzed code")
    func xmlEscapesRegressionAttributes() {
        let results = [
            ComplexityResult(
                filePath: "/r/A&B.swift",
                functions: [function("<\"&>", cyclomatic: 20, cognitive: 0, line: 1)])
        ]
        let xml = OutputFormatter().format(
            results: results, format: .xml, options: options(current: results, recorded: []))
        #expect(
            xml.contains(
                "<regression file=\"/r/A&amp;B.swift\" name=\"&lt;&quot;&amp;&gt;\" line=\"1\""))
    }
}
