import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// The index records `map(helper)` as a reference to `helper`, not as a
    /// call, so the method graph must follow references.
    /// Expected values: see Fixtures/lcom4_method_references.swift.
    @Suite("Semantic LCOM4 with methods used as values", .tags(.integration, .calculators))
    struct SemanticLCOMMethodReferenceTests {

        @Test("A method passed as a value is linked to the method that passes it")
        func methodsUsedAsValuesAreLinked() async throws {
            let lcom4ByType = try await lcom4ByTypeOfMethodReferenceFixture()

            let expected = [
                "PassedAsValue": 1,
                "PassedAsValueThroughSelf": 1,
                "PassedAsValueInAccessor": 1,
            ]
            #expect(lcom4ByType.filter { expected.keys.contains($0.key) } == expected)
        }

        @Test("A called method is linked to its caller")
        func calledMethodsAreLinked() async throws {
            let lcom4ByType = try await lcom4ByTypeOfMethodReferenceFixture()

            let expected = ["CalledDirectly": 1, "CalledInClosure": 1]
            #expect(lcom4ByType.filter { expected.keys.contains($0.key) } == expected)
        }

        @Test("A method that nothing uses is a group of its own")
        func unusedMethodsStayApart() async throws {
            let lcom4ByType = try await lcom4ByTypeOfMethodReferenceFixture()

            let expected = ["NeverUsed": 2, "ShadowedByLocal": 2, "OverloadPassedAsValue": 2]
            #expect(lcom4ByType.filter { expected.keys.contains($0.key) } == expected)
        }

        private func lcom4ByTypeOfMethodReferenceFixture() async throws -> [String: Int] {
            var lcom4ByType: [String: Int] = [:]
            try await withIndexStore(ofFixtures: ["lcom4_method_references"]) { sources, store in
                let analyzer = try ComplexityAnalyzer(indexStorePath: store)
                let source = try String(contentsOf: sources[0], encoding: .utf8)
                let result = try await analyzer.analyze(
                    sourceFile: Parser.parse(source: source), filePath: sources[0].path
                )
                lcom4ByType = Dictionary(
                    uniqueKeysWithValues: (result.classCohesions ?? []).map { ($0.name, $0.lcom4) }
                )
            }
            return lcom4ByType
        }
    }

#endif
