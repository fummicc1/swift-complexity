import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// Syntax fallback must keep same-named methods apart.
    @Suite("Semantic LCOM4 syntax fallback with overloads", .tags(.integration, .calculators))
    struct SemanticLCOMSyntaxOverloadTests {

        /// Expected values: see Fixtures/lcom4_syntax_overloads.swift.
        @Test("Syntax fallback keeps overloads and initializers apart")
        func overloadsAreSeparateMethods() async throws {
            // Any indexed fixture works: the analyzed one must stay unindexed.
            try await withIndexStore(ofFixtures: ["lcom4_overloads"]) { _, store in
                let file = try fixtureURL("lcom4_syntax_overloads")
                let analyzer = try ComplexityAnalyzer(indexStorePath: store)
                let source = try String(contentsOf: file, encoding: .utf8)
                let result = try await analyzer.analyze(
                    sourceFile: Parser.parse(source: source), filePath: file.path
                )
                let lcom4ByType = Dictionary(
                    uniqueKeysWithValues: (result.classCohesions ?? []).map { ($0.name, $0.lcom4) }
                )

                #expect(
                    lcom4ByType == [
                        "TypeOverloads": 2,
                        "LabelOverloads": 2,
                        "SeveralInitializers": 2,
                        "CallPicksOverloadByLabels": 2,
                        "CallToTypeOverloads": 1,
                        "CallWithTrailingClosure": 1,
                        "TrailingClosureOverloads": 1,
                        "SeveralTrailingClosures": 1,
                        "CallWithDefaultArgument": 1,
                    ]
                )
            }
        }
    }

#endif
