import Foundation

/// A syntax construct that adds to a complexity value. The raw value is the
/// construct as written in source and is what the JSON and XML output carry.
public enum ComplexityConstruct: String, Codable, Hashable, Sendable, CaseIterable {
    case `if`
    case elseIf = "else if"
    case `else`
    case `guard`
    case `for`
    case `where`
    case `while`
    case `repeat`
    case `switch`
    case `case`
    case `catch`
    case ternary = "?:"
    case and = "&&"
    case or = "||"
    case nilCoalescing = "??"
}

/// One syntax construct that added to a function's complexity.
public struct ComplexityContribution: Codable, Hashable, Sendable {
    /// Where the construct starts (its keyword or operator). The column
    /// counts UTF-8 bytes, like `FunctionComplexity.location`.
    public let location: SourceLocation

    public let construct: ComplexityConstruct

    /// Points this construct added, including `nesting`.
    public let points: Int

    /// The part of `points` that comes from the nesting level. Only cognitive
    /// complexity has it; `nil` for cyclomatic contributions.
    public let nesting: Int?

    public init(
        location: SourceLocation, construct: ComplexityConstruct, points: Int,
        nesting: Int? = nil
    ) {
        self.location = location
        self.construct = construct
        self.points = points
        self.nesting = nesting
    }
}

/// The constructs behind a function's two complexity values.
///
/// `cognitive` points sum to the cognitive complexity. `cyclomatic` points
/// sum to the cyclomatic complexity minus 1, the base value every function
/// starts from.
public struct ComplexityBreakdown: Codable, Hashable, Sendable {
    public let cyclomatic: [ComplexityContribution]
    public let cognitive: [ComplexityContribution]

    public init(cyclomatic: [ComplexityContribution], cognitive: [ComplexityContribution]) {
        self.cyclomatic = cyclomatic
        self.cognitive = cognitive
    }
}
