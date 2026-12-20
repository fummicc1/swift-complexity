import Foundation
import SwiftSyntax

/// Expects an operator-folded tree (see `ComplexityAnalyzer.foldingOperators(in:)`):
/// ternaries and `??` are only visible as `TernaryExprSyntax` /
/// `InfixOperatorExprSyntax` after folding.
class CyclomaticComplexityCalculator: FunctionBodyVisitor {
    /// Every function starts from one path through it.
    static let baseComplexity = 1

    private var scored: [ScoredConstruct] = []

    func calculate(for codeBlock: CodeBlockSyntax?) -> Int {
        Self.baseComplexity + score(codeBlock).totalPoints
    }

    /// The decision points in the body. Their points sum to the complexity
    /// minus `baseComplexity`.
    func score(_ codeBlock: CodeBlockSyntax?) -> [ScoredConstruct] {
        guard let codeBlock = codeBlock else { return [] }

        scored = []
        walk(codeBlock)
        defer { scored = [] }
        return scored
    }

    private func add(_ points: Int, _ construct: ComplexityConstruct, at node: some SyntaxProtocol)
    {
        scored.append(
            ScoredConstruct(
                construct: construct, points: points, nesting: nil,
                position: node.positionAfterSkippingLeadingTrivia))
    }

    public override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
        let isElseIf = node.parent?.is(IfExprSyntax.self) ?? false
        add(node.conditions.count, isElseIf ? .elseIf : .if, at: node.ifKeyword)
        return .visitChildren
    }

    public override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
        add(node.conditions.count, .guard, at: node.guardKeyword)
        return .visitChildren
    }

    public override func visit(_ node: WhileStmtSyntax) -> SyntaxVisitorContinueKind {
        add(node.conditions.count, .while, at: node.whileKeyword)
        return .visitChildren
    }

    public override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
        add(1, .for, at: node.forKeyword)
        if let whereClause = node.whereClause {
            add(1, .where, at: whereClause.whereKeyword)
        }
        return .visitChildren
    }

    // Repeat-while loops
    public override func visit(_ node: RepeatStmtSyntax) -> SyntaxVisitorContinueKind {
        add(1, .repeat, at: node.repeatKeyword)
        return .visitChildren
    }

    // Switch cases
    public override func visit(_ node: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
        if case .case(let label) = node.label {
            add(1, .case, at: label.caseKeyword)
        }
        return .visitChildren
    }

    // Catch clauses
    public override func visit(_ node: CatchClauseSyntax) -> SyntaxVisitorContinueKind {
        add(1, .catch, at: node.catchKeyword)
        return .visitChildren
    }

    // Ternary conditional operator
    public override func visit(_ node: TernaryExprSyntax) -> SyntaxVisitorContinueKind {
        add(1, .ternary, at: node.questionMark)
        return .visitChildren
    }

    public override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
        // Only one clause is compiled, so the most complex one stands for the directive.
        let outer = scored
        var best: [ScoredConstruct] = []
        for clause in node.clauses {
            guard let elements = clause.elements else { continue }
            scored = []
            walk(elements)
            if scored.totalPoints > best.totalPoints { best = scored }
        }
        scored = outer + best
        return .skipChildren
    }

    // Logical operators (AND)
    public override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        let operatorText = node.operator.description.trimmingCharacters(
            in: .whitespacesAndNewlines)
        if let construct = ComplexityConstruct(rawValue: operatorText),
            construct == .and || construct == .or
        {
            add(1, construct, at: node.operator)
        }
        return .visitChildren
    }

    // Nil coalescing operator
    public override func visit(_ node: InfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        let operatorText = node.operator.description.trimmingCharacters(
            in: .whitespacesAndNewlines)
        if operatorText == ComplexityConstruct.nilCoalescing.rawValue {
            add(1, .nilCoalescing, at: node.operator)
        }
        return .visitChildren
    }
}
