import Foundation
import Testing

@testable import SwiftComplexityCore

/// Builds one function for the baseline tests. `line` only has to be unique
/// within a file, so the default suits single-function cases.
func f(
    type: String? = "T",
    signature: String = "func s()",
    cyclomatic: Int,
    cognitive: Int,
    line: Int = 1,
    suppressed: Set<SuppressedMetric>? = nil
) -> FunctionComplexity {
    FunctionComplexity(
        name: signature,
        signature: signature,
        cyclomaticComplexity: cyclomatic,
        cognitiveComplexity: cognitive,
        location: SourceLocation(line: line, column: 5),
        enclosingTypeName: type,
        suppressedMetrics: suppressed)
}

func file(_ path: String, _ functions: FunctionComplexity...) -> ComplexityResult {
    ComplexityResult(filePath: path, functions: functions)
}

@Suite("JSON report shape", .tags(.unit, .formatters))
struct JSONReportShapeTests {

    private func jsonObject(_ output: String) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: Data(output.utf8))
        return try #require(object as? [String: Any])
    }

    @Test("JSON without a baseline has toolVersion and files only")
    func jsonWithoutBaseline() throws {
        let output = OutputFormatter().format(
            results: [file("/r/A.swift", f(cyclomatic: 20, cognitive: 5))],
            format: .json, options: OutputOptions())

        let root = try jsonObject(output)
        #expect(Set(root.keys) == ["files", "toolVersion"])
        #expect(root["toolVersion"] as? String == SwiftComplexityVersion.current)
        #expect((root["files"] as? [Any])?.count == 1)
    }

    @Test("JSON output is byte-identical across encodings")
    func jsonIsStable() throws {
        let cohesion = ClassCohesion(
            name: "T", type: .class, lcom4: 3, methodCount: 2, propertyCount: 1,
            location: SourceLocation(line: 1, column: 1),
            suppressedMetrics: [.lcom4, .coupling])
        let coupling = TypeCoupling(
            name: "T", kind: .class, fanIn: 1, fanOut: 2,
            location: SourceLocation(line: 1, column: 1),
            suppressedMetrics: [.coupling, .lcom4])
        let result = ComplexityResult(
            filePath: "/r/A.swift",
            functions: [f(cyclomatic: 20, cognitive: 5, suppressed: [.cyclomatic, .cognitive])],
            classCohesions: [cohesion],
            typeCouplings: [coupling])

        let outputs = (0..<20).map { _ in
            OutputFormatter().format(results: [result], format: .json, options: OutputOptions())
        }

        #expect(Set(outputs).count == 1)
        let first = try #require(outputs.first)
        #expect(first.hasPrefix("{\"files\":"))
        #expect(first.contains("\"suppressedMetrics\":[\"cognitive\",\"cyclomatic\"]"))
        #expect(first.contains("\"suppressedMetrics\":[\"coupling\",\"lcom4\"]"))
    }

    @Test("Sorted suppressedMetrics decode back to the same values")
    func suppressedMetricsRoundTrip() throws {
        let function = f(cyclomatic: 20, cognitive: 5, suppressed: [.cyclomatic, .cognitive])
        let cohesion = ClassCohesion(
            name: "T", type: .class, lcom4: 3, methodCount: 2, propertyCount: 1,
            location: SourceLocation(line: 1, column: 1),
            suppressedMetrics: [.lcom4, .coupling])
        let coupling = TypeCoupling(
            name: "T", kind: .class, fanIn: 1, fanOut: 2,
            location: SourceLocation(line: 1, column: 1),
            suppressedMetrics: [.coupling, .lcom4])

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        #expect(
            try decoder.decode(FunctionComplexity.self, from: encoder.encode(function)) == function)
        #expect(try decoder.decode(ClassCohesion.self, from: encoder.encode(cohesion)) == cohesion)
        #expect(try decoder.decode(TypeCoupling.self, from: encoder.encode(coupling)) == coupling)
    }
}
