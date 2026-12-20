import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// Methods the compiler or a macro generates must not join the method graph.
    @Suite("Semantic LCOM4 with implicit members", .tags(.integration, .calculators))
    struct SemanticLCOMImplicitMemberTests {

        /// Expected values: see Fixtures/lcom4_implicit_members.swift.
        @Test("Generated methods are left out of LCOM4")
        func generatedMethodsAreIgnored() async throws {
            try await withIndexStore(ofFixtures: ["lcom4_implicit_members"]) { sources, store in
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
                        "MemberwiseOnly": 1,
                        "ObservableCounter": 1,
                        "ExplicitInit": 2,
                    ]
                )
            }
        }
    }

#endif
