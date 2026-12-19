/// The outcome of comparing a run against a baseline: which threshold
/// violations are new or worse than recorded, and how many are tolerated
/// because they are no worse.
public struct BaselineComparison: Sendable {
    /// How one metric of a violating function differs from the baseline.
    public enum Change: Sendable, Equatable {
        /// The violation is not in the baseline. `previous` is the recorded
        /// value when the function existed below the threshold, `nil` when the
        /// function has no counterpart.
        case new(previous: Int?)
        /// The baseline already violated the threshold and the value has risen.
        case worsened(previous: Int)
    }

    /// A function with at least one new or worsened metric.
    public struct Regression: Sendable {
        public let filePath: String
        public let function: FunctionComplexity
        public let changes: [SuppressedMetric: Change]

        var isNew: Bool {
            changes.values.contains { change in
                if case .new = change { return true }
                return false
            }
        }
    }

    public let regressions: [Regression]

    /// Functions counted once each: new when any metric is new, otherwise worsened.
    public let newCount: Int
    public let worsenedCount: Int

    /// Functions that violate the threshold without being new or worse.
    public let toleratedCount: Int

    /// Analyzed files that were paired with a file of the baseline.
    public let matchedFileCount: Int
    public let currentFileCount: Int
    public let baselineFileCount: Int

    public let baselineToolVersion: String?

    private let changesByFunction: [FunctionID: [SuppressedMetric: Change]]

    init(
        regressions: [Regression],
        toleratedCount: Int,
        matchedFileCount: Int,
        currentFileCount: Int,
        baselineFileCount: Int,
        baselineToolVersion: String?
    ) {
        self.regressions = regressions
        self.newCount = regressions.count { $0.isNew }
        self.worsenedCount = regressions.count { !$0.isNew }
        self.toleratedCount = toleratedCount
        self.matchedFileCount = matchedFileCount
        self.currentFileCount = currentFileCount
        self.baselineFileCount = baselineFileCount
        self.baselineToolVersion = baselineToolVersion
        self.changesByFunction = Dictionary(
            regressions.map { (FunctionID($0.function, in: $0.filePath), $0.changes) },
            uniquingKeysWith: { first, _ in first })
    }

    /// The new or worsened metrics of `function`; empty when it has none.
    public func changes(
        for function: FunctionComplexity, in filePath: String
    ) -> [SuppressedMetric: Change] {
        changesByFunction[FunctionID(function, in: filePath)] ?? [:]
    }

    /// Function-level metrics in the order every output lists them.
    static let metricOrder: [SuppressedMetric] = [.cyclomatic, .cognitive]

    private struct FunctionID: Hashable {
        let filePath: String
        let location: SourceLocation

        init(_ function: FunctionComplexity, in filePath: String) {
            self.filePath = filePath
            self.location = function.location
        }
    }
}

// MARK: - Messages

extension BaselineComparison {
    /// One line for standard error, e.g.
    /// `baseline: 1 new, 1 worsened, 205 unchanged or improved (124 of 126 files matched)`.
    public var summary: String {
        "baseline: \(newCount) new, \(worsenedCount) worsened, "
            + "\(toleratedCount) unchanged or improved "
            + "(\(matchedFileCount) of \(currentFileCount) files matched)"
    }

    /// A warning when the baseline was written by another version, whose
    /// counting rules may differ. `nil` when the versions are the same.
    public func versionWarning(currentVersion: String) -> String? {
        guard baselineToolVersion != currentVersion else { return nil }
        let baselineVersion = baselineToolVersion ?? "1.8.0 or earlier"
        return "Warning: baseline was created by swift-complexity \(baselineVersion) "
            + "(this is \(currentVersion)). Values can differ for unchanged code; "
            + "recreate the baseline if unexpected violations appear."
    }

    /// A warning when both sides have files and none could be paired, which
    /// usually means the baseline belongs to another project.
    public var unmatchedFilesWarning: String? {
        guard currentFileCount > 0, baselineFileCount > 0, matchedFileCount == 0 else {
            return nil
        }
        return "Warning: no file in the baseline matches the analyzed files. "
            + "Every violation is reported as new."
    }
}

// MARK: - Reporting

extension BaselineComparison.Change {
    var previous: Int? {
        switch self {
        case .new(let previous): return previous
        case .worsened(let previous): return previous
        }
    }

    /// The word every output format uses for this change.
    var kind: String {
        switch self {
        case .new: return "new"
        case .worsened: return "worsened"
        }
    }
}

extension BaselineComparison {
    /// One new or worsened metric of a function, with its current value.
    struct MetricChange {
        let metric: SuppressedMetric
        let value: Int
        let change: Change
    }

    /// The changes of `function` in the order every output lists metrics.
    func metricChanges(
        for function: FunctionComplexity, in filePath: String
    ) -> [MetricChange] {
        let changes = changes(for: function, in: filePath)
        return Self.metricOrder.compactMap { metric in
            guard let change = changes[metric], let value = function.complexity(for: metric)
            else { return nil }
            return MetricChange(metric: metric, value: value, change: change)
        }
    }
}
