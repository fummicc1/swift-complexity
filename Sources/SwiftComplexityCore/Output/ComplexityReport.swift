import Foundation

/// Top-level shape of `--format json`.
struct ComplexityReport: Encodable {
    let toolVersion: String
    let files: [ComplexityResult]
    let baselineComparison: Comparison?

    struct Comparison: Encodable {
        let newCount: Int
        let worsenedCount: Int
        let toleratedCount: Int
        let regressions: [Regression]
    }

    /// One new or worsened metric. A function with two has two entries.
    struct Regression: Encodable {
        let filePath: String
        let name: String
        let signature: String
        let enclosingTypeName: String?
        let line: Int
        let metric: SuppressedMetric
        let value: Int
        let baselineValue: Int?
        let kind: String
    }

    init(toolVersion: String, files: [ComplexityResult], comparison: BaselineComparison?) {
        self.toolVersion = toolVersion
        self.files = files
        self.baselineComparison = comparison.map { comparison in
            Comparison(
                newCount: comparison.newCount,
                worsenedCount: comparison.worsenedCount,
                toleratedCount: comparison.toleratedCount,
                regressions: comparison.regressions.flatMap { regression in
                    comparison.metricChanges(for: regression.function, in: regression.filePath)
                        .map { entry in
                            Regression(
                                filePath: regression.filePath,
                                name: regression.function.name,
                                signature: regression.function.signature,
                                enclosingTypeName: regression.function.enclosingTypeName,
                                line: regression.function.location.line,
                                metric: entry.metric,
                                value: entry.value,
                                baselineValue: entry.change.previous,
                                kind: entry.change.kind)
                        }
                })
        }
    }

    func encodedString() throws -> String {
        let encoder = JSONEncoder()
        // A report is also a baseline: one that is committed must not change
        // between two runs over the same code.
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }
}

extension KeyedEncodingContainer {
    /// Picked over the generic `encodeIfPresent` by the synthesized `encode(to:)`
    /// of every model in this module, because a `Set` encodes in a different
    /// order on each run.
    mutating func encodeIfPresent(_ value: Set<SuppressedMetric>?, forKey key: Key) throws {
        guard let value else { return }
        try encode(value.sorted { $0.rawValue < $1.rawValue }, forKey: key)
    }
}
