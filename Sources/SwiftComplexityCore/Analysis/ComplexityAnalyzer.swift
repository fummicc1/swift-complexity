import Foundation
import SwiftOperators
import SwiftSyntax

public protocol ComplexityAnalyzing {
    func analyze(sourceFile: SourceFileSyntax, filePath: String) async throws -> ComplexityResult
}

public actor ComplexityAnalyzer: ComplexityAnalyzing {
    private let cyclomaticCalculator: CyclomaticComplexityCalculator
    private let cognitiveCalculator: CognitiveComplexityCalculator
    private let functionDetector: FunctionDetector
    private let nominalTypeDetector: NominalTypeDetector
    private let enableLCOM4: Bool
    private let recordsContributions: Bool

    #if IndexStore
        private let lcomCalculator: SemanticLCOMCalculator?

        /// The index store opened for this analyzer, shared with other
        /// index-backed passes (coupling) so the database is populated once.
        /// Immutable and Sendable, so cross-actor access needs no await.
        let sharedIndexStore: SharedIndexStore?
    #endif

    /// Whether the index store passed to `init` opened but holds no index
    /// data. LCOM4 then reads each type from its own file only, and coupling
    /// has nothing to count, so callers should tell the user. False when no
    /// store was passed.
    public nonisolated let indexStoreIsEmpty: Bool

    /// Initialize the analyzer
    /// - Parameters:
    ///   - indexStorePath: Optional IndexStore path for index-backed analysis: `.build/out` after `swift build` with Swift 6.4 or later, `.build/debug/index/store` before that. If nil, LCOM4 and coupling are disabled.
    ///   - toolchainPath: Optional Swift toolchain path (e.g., ~/.local/share/swiftly/toolchains/swift-6.2).
    ///                    On macOS, if nil, Xcode toolchain is auto-detected. On Linux, this is required for index-backed analysis.
    ///   - lcom4Enabled: Whether LCOM4 cohesion is computed when an index
    ///     store is available. Coupling-only runs pass false so cohesion
    ///     fields stay absent from their output.
    ///   - recordsContributions: Whether each function carries the constructs
    ///     behind its complexity values (`FunctionComplexity.contributions`).
    ///   - excludePatterns: `--exclude` patterns; extensions in matching files skip LCOM4.
    public init(
        indexStorePath: URL? = nil, toolchainPath: URL? = nil, lcom4Enabled: Bool = true,
        recordsContributions: Bool = false, excludePatterns: [String] = []
    ) throws {
        self.recordsContributions = recordsContributions
        self.cyclomaticCalculator = CyclomaticComplexityCalculator(viewMode: .sourceAccurate)
        self.cognitiveCalculator = CognitiveComplexityCalculator(viewMode: .sourceAccurate)
        self.functionDetector = FunctionDetector(viewMode: .sourceAccurate)
        self.nominalTypeDetector = NominalTypeDetector(viewMode: .sourceAccurate)

        // LCOM4: semantic analysis through IndexStoreDB
        if let indexStorePath = indexStorePath {
            #if IndexStore
                let store = try IndexStoreService.open(
                    indexStorePath: indexStorePath, toolchainPath: toolchainPath)
                self.sharedIndexStore = store
                self.indexStoreIsEmpty = store.isEmpty
                self.lcomCalculator =
                    lcom4Enabled
                    ? SemanticLCOMCalculator(
                        indexStore: store, exclusion: PathExclusion(patterns: excludePatterns)
                    )
                    : nil
                self.enableLCOM4 = lcom4Enabled
            #else
                throw IndexStoreError.unavailableInThisBuild
            #endif
        } else {
            #if IndexStore
                self.sharedIndexStore = nil
                self.lcomCalculator = nil
            #endif
            self.indexStoreIsEmpty = false
            self.enableLCOM4 = false
        }
    }

    public func analyze(sourceFile: SourceFileSyntax, filePath: String) async throws
        -> ComplexityResult
    {
        // Existing function complexity calculation
        let foldedFile = Self.foldingOperators(in: sourceFile)
        let functions = functionDetector.detectFunctions(in: foldedFile)
        let converter = contributionConverter(for: foldedFile)
        var functionComplexities: [FunctionComplexity] = []

        for function in functions {
            let cyclomatic = cyclomaticCalculator.score(function.body)
            let cognitive = cognitiveCalculator.score(function.body)

            let functionComplexity = FunctionComplexity(
                name: function.name,
                signature: function.signature,
                cyclomaticComplexity: CyclomaticComplexityCalculator.baseComplexity
                    + cyclomatic.totalPoints,
                cognitiveComplexity: cognitive.totalPoints,
                location: function.location,
                endLocation: function.endLocation,
                enclosingTypeName: function.enclosingTypeName,
                suppressedMetrics: function.suppressedMetrics.isEmpty
                    ? nil : function.suppressedMetrics,
                contributions: converter.map {
                    ComplexityBreakdown(
                        cyclomatic: cyclomatic.contributions(using: $0),
                        cognitive: cognitive.contributions(using: $0))
                }
            )

            functionComplexities.append(functionComplexity)
        }

        // LCOM4 calculation (only if enabled)
        var classCohesions: [ClassCohesion]? = nil

        #if IndexStore
            if enableLCOM4, let lcomCalculator = lcomCalculator {
                let nominalTypes = nominalTypeDetector.detectTypes(in: sourceFile)
                var cohesions: [ClassCohesion] = []

                for detectedType in nominalTypes {
                    let measurement = try await lcomCalculator.measure(
                        for: detectedType,
                        in: filePath
                    )

                    // Body members from syntax; extension methods (any file) from the index
                    let (bodyMethods, properties) = extractMemberCounts(
                        from: detectedType.members
                    )
                    let extensionMethods = try await lcomCalculator.countExtensionMethods(
                        of: detectedType,
                        in: filePath
                    )
                    let methods = bodyMethods + extensionMethods

                    // Convert NominalTypeKind to NominalType
                    let nominalType: NominalType
                    switch detectedType.type {
                    case .class:
                        nominalType = .class
                    case .struct:
                        nominalType = .struct
                    case .actor:
                        nominalType = .actor
                    }

                    let cohesion = ClassCohesion(
                        name: detectedType.name,
                        type: nominalType,
                        lcom4: measurement.lcom4,
                        methodCount: methods,
                        propertyCount: properties,
                        location: detectedType.location,
                        suppressedMetrics: detectedType.suppressedMetrics.isEmpty
                            ? nil : detectedType.suppressedMetrics,
                        groups: measurement.reportedGroups(recorded: recordsContributions)
                    )

                    cohesions.append(cohesion)
                }

                classCohesions = cohesions.isEmpty ? nil : cohesions
            }
        #endif

        return ComplexityResult(
            filePath: filePath,
            functions: functionComplexities,
            classCohesions: classCohesions
        )
    }

    // MARK: - Private Helpers

    private func contributionConverter(for sourceFile: SourceFileSyntax)
        -> SourceLocationConverter?
    {
        guard recordsContributions else { return nil }
        return SourceLocationConverter(fileName: "", tree: sourceFile)
    }

    static func foldingOperators(in sourceFile: SourceFileSyntax) -> SourceFileSyntax {
        let folded = OperatorTable.standardOperators.foldAll(sourceFile) { _ in }
        return folded.as(SourceFileSyntax.self) ?? sourceFile
    }

    /// Count members (methods and properties)
    private func extractMemberCounts(from members: MemberBlockItemListSyntax) -> (
        methods: Int, properties: Int
    ) {
        var methodCount = 0
        var propertyCount = 0

        for member in members {
            let (propery, method) = member.countPropertyAndMethodCount()
            propertyCount += propery
            methodCount += method
        }

        return (methodCount, propertyCount)
    }
}

extension MemberBlockItemSyntax {
    fileprivate func countPropertyAndMethodCount() -> (property: Int, method: Int) {
        var propertyCount: Int = 0
        var methodCount: Int = 0

        // Method detection
        if let functionDecl = decl.as(FunctionDeclSyntax.self) {
            let isStatic = functionDecl.modifiers.contains { $0.name.text == "static" }
            if !isStatic {
                methodCount += 1
            }
        } else if decl.is(InitializerDeclSyntax.self) {
            methodCount += 1
        } else if decl.is(DeinitializerDeclSyntax.self) {
            methodCount += 1
        }
        // Property detection
        else if let variableDecl = decl.as(VariableDeclSyntax.self) {
            let (propery, method) = variableDecl.countPropertyAndMethodCount()
            propertyCount += propery
            methodCount += method
        }
        return (property: propertyCount, method: methodCount)
    }
}

extension VariableDeclSyntax {
    fileprivate func countPropertyAndMethodCount() -> (property: Int, method: Int) {
        var propertyCount: Int = 0

        let isStatic = modifiers.contains { $0.name.text == "static" }
        if !isStatic {
            for binding in bindings {
                if binding.pattern.is(IdentifierPatternSyntax.self) {
                    // Exclude computed properties
                    if binding.accessorBlock == nil {
                        propertyCount += 1
                    }
                }
            }
        }
        return (property: propertyCount, method: 0)
    }
}
