/// Classifies the threshold violations of a run against a baseline.
public enum BaselineComparator {
    /// - Parameters:
    ///   - configuration: Per-type thresholds. They are applied to the baseline
    ///     values too; the threshold the baseline was created with is unknown.
    ///   - fallbackThreshold: The `--threshold` value, if any.
    ///   - metrics: The metrics that take part in threshold judgments.
    public static func compare(
        current: [ComplexityResult],
        baseline: BaselineFile,
        configuration: ThresholdConfiguration = .empty,
        fallbackThreshold: Int?,
        metrics: Set<SuppressedMetric> = SuppressedMetric.functionLevel
    ) -> BaselineComparison {
        let filePairs = PathMatcher.match(
            current: current.map(\.filePath), baseline: baseline.files.map(\.filePath))
        let recorded = recordedValues(current: current, baseline: baseline, filePairs: filePairs)

        var regressions: [BaselineComparison.Regression] = []
        var toleratedCount = 0
        for (fileIndex, result) in current.enumerated() {
            for (functionIndex, function) in result.functions.enumerated() {
                guard
                    let threshold = configuration.threshold(
                        forTypeName: function.enclosingTypeName, fallback: fallbackThreshold)
                else { continue }
                let exceeding = function.exceedingMetrics(threshold: threshold, among: metrics)
                guard !exceeding.isEmpty else { continue }

                let position = Position(file: fileIndex, function: functionIndex)
                var changes: [SuppressedMetric: BaselineComparison.Change] = [:]
                for metric in exceeding {
                    guard let value = function.complexity(for: metric) else { continue }
                    changes[metric] = change(
                        value: value, recorded: recorded[position]?[metric], threshold: threshold)
                }
                if changes.isEmpty {
                    toleratedCount += 1
                } else {
                    regressions.append(
                        .init(filePath: result.filePath, function: function, changes: changes))
                }
            }
        }

        return BaselineComparison(
            regressions: regressions,
            toleratedCount: toleratedCount,
            matchedFileCount: filePairs.count,
            currentFileCount: current.count,
            baselineFileCount: baseline.files.count,
            baselineToolVersion: baseline.toolVersion)
    }

    private static func change(
        value: Int, recorded: Int?, threshold: Int
    ) -> BaselineComparison.Change? {
        guard let recorded else { return .new(previous: nil) }
        guard value > recorded else { return nil }
        return recorded < threshold ? .new(previous: recorded) : .worsened(previous: recorded)
    }

    // MARK: - Matching functions

    private struct Position: Hashable {
        let file: Int
        let function: Int
    }

    private struct Key: Hashable {
        let typeName: String?
        let signature: String

        init(_ function: FunctionComplexity) {
            typeName = function.enclosingTypeName
            signature = function.signature
        }
    }

    /// The baseline value each current function is compared with, per metric.
    /// A function or metric without an entry has no counterpart.
    private static func recordedValues(
        current: [ComplexityResult],
        baseline: BaselineFile,
        filePairs: [Int: Int]
    ) -> [Position: [SuppressedMetric: Int]] {
        var recorded: [Position: [SuppressedMetric: Int]] = [:]
        var movedCurrent: [Key: [Position]] = [:]
        var movedBaseline: [Key: [FunctionComplexity]] = [:]
        var pairedBaselineFiles: Set<Int> = []

        for (fileIndex, result) in current.enumerated() {
            let currentGroups = positionsByKey(result.functions, file: fileIndex)
            guard let baselineIndex = filePairs[fileIndex] else {
                collectMoveCandidates(currentGroups, into: &movedCurrent)
                continue
            }
            pairedBaselineFiles.insert(baselineIndex)
            let baselineGroups = Dictionary(
                grouping: baseline.files[baselineIndex].functions, by: Key.init)

            for (key, positions) in currentGroups {
                guard let counterparts = baselineGroups[key] else {
                    collectMoveCandidates([key: positions], into: &movedCurrent)
                    continue
                }
                pairByRank(
                    positions, in: result.functions, with: counterparts, into: &recorded)
            }
            for (key, functions) in baselineGroups where currentGroups[key] == nil {
                collectMoveCandidates([key: functions], into: &movedBaseline)
            }
        }

        for (baselineIndex, result) in baseline.files.enumerated()
        where !pairedBaselineFiles.contains(baselineIndex) {
            collectMoveCandidates(
                Dictionary(grouping: result.functions, by: Key.init), into: &movedBaseline)
        }

        // A function that left its file is the same function only when exactly
        // one candidate exists on each side; anything else would be a guess.
        for (key, positions) in movedCurrent {
            guard
                positions.count == 1, let position = positions.first,
                let candidates = movedBaseline[key], candidates.count == 1,
                let counterpart = candidates.first
            else { continue }
            recorded[position] = values(of: counterpart)
        }
        return recorded
    }

    private static func positionsByKey(
        _ functions: [FunctionComplexity], file: Int
    ) -> [Key: [Position]] {
        var groups: [Key: [Position]] = [:]
        for (index, function) in functions.enumerated() {
            groups[Key(function), default: []].append(Position(file: file, function: index))
        }
        return groups
    }

    /// Only a function whose key is unique in its file can be followed to
    /// another file.
    private static func collectMoveCandidates<Element>(
        _ groups: [Key: [Element]], into candidates: inout [Key: [Element]]
    ) {
        for (key, elements) in groups where elements.count == 1 {
            candidates[key, default: []].append(contentsOf: elements)
        }
    }

    /// Functions sharing a key cannot be told apart, so each metric is compared
    /// rank by rank: the highest current value with the highest recorded one.
    private static func pairByRank(
        _ positions: [Position],
        in functions: [FunctionComplexity],
        with counterparts: [FunctionComplexity],
        into recorded: inout [Position: [SuppressedMetric: Int]]
    ) {
        for metric in BaselineComparison.metricOrder {
            let currentRanked = positions.sorted {
                (functions[$0.function].complexity(for: metric) ?? 0)
                    > (functions[$1.function].complexity(for: metric) ?? 0)
            }
            let recordedRanked = counterparts.compactMap { $0.complexity(for: metric) }
                .sorted(by: >)
            for (position, value) in zip(currentRanked, recordedRanked) {
                recorded[position, default: [:]][metric] = value
            }
        }
    }

    private static func values(of function: FunctionComplexity) -> [SuppressedMetric: Int] {
        var values: [SuppressedMetric: Int] = [:]
        for metric in BaselineComparison.metricOrder {
            values[metric] = function.complexity(for: metric)
        }
        return values
    }
}
