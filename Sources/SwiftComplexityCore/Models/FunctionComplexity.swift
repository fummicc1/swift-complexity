import Foundation

/// A metric that can be excluded from threshold checks via a
/// `// swift-complexity:disable` comment.
///
/// `cyclomatic`/`cognitive` apply to function-level declarations,
/// `lcom4` and `coupling` to type declarations. Which subset a
/// directive can actually suppress is decided by the declaration it
/// precedes — see `SuppressedMetric.functionLevel`/`typeLevel`.
public enum SuppressedMetric: String, Codable, Hashable, Sendable, CaseIterable {
    case cyclomatic
    case cognitive
    case lcom4
    case coupling
}

extension SuppressedMetric {
    /// Metrics a directive above a function-level declaration can suppress.
    public static let functionLevel: Set<SuppressedMetric> = [.cyclomatic, .cognitive]

    /// Metrics a directive above a type declaration can suppress.
    /// `lcom4` applies to class/struct/actor; `coupling` additionally applies
    /// to enum/protocol — declaration kinds narrow this set further where
    /// a metric is not applicable.
    public static let typeLevel: Set<SuppressedMetric> = [.lcom4, .coupling]
}

/// Represents complexity metrics for a single function or method
public struct FunctionComplexity: Codable, Hashable, Sendable {
    /// Function or method name
    public let name: String

    /// Function signature for disambiguation
    public let signature: String

    /// Cyclomatic complexity value
    public let cyclomaticComplexity: Int

    /// Cognitive complexity value
    public let cognitiveComplexity: Int

    /// Location in source code
    public let location: SourceLocation

    /// End of the declaration (its closing brace). Together with `location`
    /// this gives the function's line range, e.g. for mapping coverage data.
    /// Optional for backward compatibility with previously encoded results.
    public let endLocation: SourceLocation?

    /// Name of the nearest enclosing nominal type (class/struct/enum/actor) or the
    /// extended type for extensions. `nil` for free (top-level) functions.
    ///
    /// Used to resolve per-type complexity thresholds. Optional for backward
    /// compatibility with previously encoded results.
    public let enclosingTypeName: String?

    /// Metrics excluded from threshold checks by a `// swift-complexity:disable`
    /// comment directly above this declaration. `nil` when nothing is
    /// suppressed; values are still reported even when suppressed, only the
    /// threshold judgment is skipped.
    public let suppressedMetrics: Set<SuppressedMetric>?

    /// The constructs that produced both values. `nil` unless the analyzer
    /// was asked to record them.
    public let contributions: ComplexityBreakdown?

    public init(
        name: String,
        signature: String,
        cyclomaticComplexity: Int,
        cognitiveComplexity: Int,
        location: SourceLocation,
        endLocation: SourceLocation? = nil,
        enclosingTypeName: String? = nil,
        suppressedMetrics: Set<SuppressedMetric>? = nil,
        contributions: ComplexityBreakdown? = nil
    ) {
        self.name = name
        self.signature = signature
        self.cyclomaticComplexity = cyclomaticComplexity
        self.cognitiveComplexity = cognitiveComplexity
        self.location = location
        self.endLocation = endLocation
        self.enclosingTypeName = enclosingTypeName
        self.suppressedMetrics = suppressedMetrics
        self.contributions = contributions
    }

    /// Whether `metric` is suppressed for this function.
    public func isSuppressed(_ metric: SuppressedMetric) -> Bool {
        suppressedMetrics?.contains(metric) ?? false
    }
}

extension FunctionComplexity {
    /// The measured value of a function-level metric; `nil` for type-level metrics.
    func complexity(for metric: SuppressedMetric) -> Int? {
        switch metric {
        case .cyclomatic: return cyclomaticComplexity
        case .cognitive: return cognitiveComplexity
        case .lcom4, .coupling: return nil
        }
    }

    /// The subset of `metrics` that is not suppressed and reaches `threshold`.
    ///
    /// Every threshold judgment (exit code, result filtering, Xcode
    /// diagnostics, SARIF results) goes through here so they cannot drift
    /// apart.
    func exceedingMetrics(
        threshold: Int, among metrics: Set<SuppressedMetric>
    ) -> Set<SuppressedMetric> {
        metrics.filter { metric in
            guard let value = complexity(for: metric), !isSuppressed(metric) else { return false }
            return value >= threshold
        }
    }
}

extension FunctionComplexity: CustomStringConvertible {
    public var description: String {
        "\(name) - Cyclomatic: \(cyclomaticComplexity), Cognitive: \(cognitiveComplexity) at \(location)"
    }
}
