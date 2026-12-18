import Foundation

/// Top-level shape of `--format json`.
struct ComplexityReport: Encodable {
    let toolVersion: String
    let files: [ComplexityResult]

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
