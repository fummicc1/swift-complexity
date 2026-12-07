import SwiftSyntax

/// A construct a calculator scored. A function's complexity value is the sum
/// of these, so the value and its breakdown cannot disagree.
struct ScoredConstruct {
    let construct: ComplexityConstruct
    let points: Int
    /// The part of `points` that comes from nesting; `nil` for cyclomatic.
    let nesting: Int?
    let position: AbsolutePosition
}

extension [ScoredConstruct] {
    var totalPoints: Int {
        reduce(0) { $0 + $1.points }
    }

    func contributions(using converter: SourceLocationConverter) -> [ComplexityContribution] {
        sorted { $0.position < $1.position }.map { scored in
            let location = converter.location(for: scored.position)
            return ComplexityContribution(
                location: SourceLocation(line: location.line, column: location.column),
                construct: scored.construct, points: scored.points, nesting: scored.nesting)
        }
    }
}
