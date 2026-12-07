import Foundation
import SwiftSyntax

/// Expects an operator-folded tree (see `ComplexityAnalyzer.foldingOperators(in:)`):
/// ternaries are only visible as `TernaryExprSyntax` after folding.
class CognitiveComplexityCalculator: FunctionBodyVisitor {
    private var scored: [ScoredConstruct] = []
    private var nestingLevel: Int = 0
    private var logicalSequenceActive: Bool = false
    private var isInElseBody: Bool = false

    func calculate(for codeBlock: CodeBlockSyntax?) -> Int {
        score(codeBlock).totalPoints
    }

    /// The constructs that add to the body's complexity. Their points sum to it.
    func score(_ codeBlock: CodeBlockSyntax?) -> [ScoredConstruct] {
        guard let codeBlock = codeBlock else { return [] }

        scored = []
        nestingLevel = 0
        logicalSequenceActive = false
        isInElseBody = false
        walk(codeBlock)
        defer { scored = [] }
        return scored
    }

    private func add(
        _ construct: ComplexityConstruct, at node: some SyntaxProtocol, nesting: Int = 0
    ) {
        scored.append(
            ScoredConstruct(
                construct: construct, points: 1 + nesting, nesting: nesting,
                position: node.positionAfterSkippingLeadingTrivia))
    }

    // If statements - increment + nesting penalty
    // Special handling: elseBody is visited at the same nesting level as the if statement
    // This ensures 'else if' is treated as a continuation, not a nested structure
    public override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
        // If this is an 'else if', it's a continuation and only adds +1
        // Otherwise, add complexity with current nesting level
        if isInElseBody {
            add(.elseIf, at: node.ifKeyword)
            isInElseBody = false  // Reset flag after consuming it
        } else {
            add(.if, at: node.ifKeyword, nesting: nestingLevel)
        }

        // Increase nesting for the if-body
        nestingLevel += 1
        walk(node.body)

        // Return to original nesting level for else-body
        // This treats 'else if' as a continuation at the same level
        nestingLevel -= 1
        if let elseBody = node.elseBody {
            // Check if this is a standalone 'else' (not 'else if')
            // An 'else if' has a conditionElementList child, while standalone 'else' doesn't
            let hasConditionList = elseBody.children(viewMode: .sourceAccurate)
                .contains { $0.kind == .conditionElementList }

            if hasConditionList {
                // This is 'else if' - set flag for the nested IfExprSyntax
                isInElseBody = true
            } else {
                // Standalone else adds +1 complexity without nesting penalty
                add(.else, at: node.elseKeyword.map(Syntax.init) ?? Syntax(elseBody))
            }

            walk(elseBody)
        }

        return .skipChildren
    }

    // Guard statements - increment only (no nesting penalty)
    // The guard condition itself doesn't create nesting
    public override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
        add(.guard, at: node.guardKeyword)
        return .visitChildren
    }

    // While loops - increment + nesting penalty
    public override func visit(_ node: WhileStmtSyntax) -> SyntaxVisitorContinueKind {
        add(.while, at: node.whileKeyword, nesting: nestingLevel)
        nestingLevel += 1

        for child in node.children(viewMode: .sourceAccurate) {
            walk(child)
        }

        nestingLevel -= 1
        return .skipChildren
    }

    // For loops - increment + nesting penalty
    public override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
        add(.for, at: node.forKeyword, nesting: nestingLevel)
        nestingLevel += 1

        for child in node.children(viewMode: .sourceAccurate) {
            walk(child)
        }

        nestingLevel -= 1
        return .skipChildren
    }

    // Repeat-while loops - increment + nesting penalty
    public override func visit(_ node: RepeatStmtSyntax) -> SyntaxVisitorContinueKind {
        add(.repeat, at: node.repeatKeyword, nesting: nestingLevel)
        nestingLevel += 1

        for child in node.children(viewMode: .sourceAccurate) {
            walk(child)
        }

        nestingLevel -= 1
        return .skipChildren
    }

    // Switch statement - single increment regardless of cases
    public override func visit(_ node: SwitchExprSyntax) -> SyntaxVisitorContinueKind {
        add(.switch, at: node.switchKeyword, nesting: nestingLevel)
        nestingLevel += 1

        for child in node.children(viewMode: .sourceAccurate) {
            walk(child)
        }

        nestingLevel -= 1
        return .skipChildren
    }

    // Catch clauses - increment + nesting penalty
    public override func visit(_ node: CatchClauseSyntax) -> SyntaxVisitorContinueKind {
        add(.catch, at: node.catchKeyword, nesting: nestingLevel)
        nestingLevel += 1

        for child in node.children(viewMode: .sourceAccurate) {
            walk(child)
        }

        nestingLevel -= 1
        return .skipChildren
    }

    // Ternary conditional operator - increment + nesting penalty
    public override func visit(_ node: TernaryExprSyntax) -> SyntaxVisitorContinueKind {
        add(.ternary, at: node.questionMark, nesting: nestingLevel)
        return .visitChildren
    }

    // Logical operators with sequence handling
    public override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        let operatorText = node.operator.description.trimmingCharacters(
            in: .whitespacesAndNewlines)
        if let construct = ComplexityConstruct(rawValue: operatorText),
            construct == .and || construct == .or
        {
            if !logicalSequenceActive {
                // First in sequence is free
                logicalSequenceActive = true
            } else {
                // Subsequent operators in sequence add complexity
                add(construct, at: node.operator)
            }
        } else {
            // Reset sequence for non-logical operators
            logicalSequenceActive = false
        }
        return .visitChildren
    }

    // Reset logical sequence when entering new expressions
    public override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        let savedSequenceState = logicalSequenceActive
        logicalSequenceActive = false

        for child in node.children(viewMode: .sourceAccurate) {
            walk(child)
        }

        logicalSequenceActive = savedSequenceState
        return .skipChildren
    }

    public override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
        // Only one clause is compiled, so the most complex one stands for the directive.
        let outer = scored
        let saved = (logicalSequenceActive, isInElseBody)
        var best: [ScoredConstruct] = []

        for clause in node.clauses {
            guard let elements = clause.elements else { continue }
            scored = []
            logicalSequenceActive = saved.0
            isInElseBody = saved.1
            walk(elements)
            if scored.totalPoints > best.totalPoints { best = scored }
        }

        scored = outer + best
        logicalSequenceActive = saved.0
        isInElseBody = saved.1
        return .skipChildren
    }
}
