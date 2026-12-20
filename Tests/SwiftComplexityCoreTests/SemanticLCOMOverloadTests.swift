import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// Overloads share a name, so the method graph must tell them apart.
    @Suite("Semantic LCOM4 with overloads", .tags(.integration, .calculators))
    struct SemanticLCOMOverloadTests {

        /// Expected values: see Fixtures/lcom4_overloads.swift.
        @Test("Overloads stay separate methods in LCOM4")
        func overloadsAreSeparateMethods() async throws {
            try await withIndexStore(ofFixtures: ["lcom4_overloads"]) { sources, store in
                let analyzer = try ComplexityAnalyzer(indexStorePath: store)
                let source = try String(contentsOf: sources[0], encoding: .utf8)
                let result = try await analyzer.analyze(
                    sourceFile: Parser.parse(source: source), filePath: sources[0].path
                )
                let lcom4ByType = Dictionary(
                    uniqueKeysWithValues: (result.classCohesions ?? []).map { ($0.name, $0.lcom4) }
                )

                #expect(
                    lcom4ByType == [
                        "OverloadedMethods": 2,
                        "OverloadedInitializers": 2,
                        "OverloadCalledByMethod": 1,
                    ]
                )
            }
        }
    }

#endif
