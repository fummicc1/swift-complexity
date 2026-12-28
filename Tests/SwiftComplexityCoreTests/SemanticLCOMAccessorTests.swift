import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// Accessor bodies hold references that no method body shows, so the
    /// method graph must follow them.
    /// Expected values: see Fixtures/lcom4_accessors.swift.
    @Suite("Semantic LCOM4 with accessors", .tags(.integration, .calculators))
    struct SemanticLCOMAccessorTests {

        @Test("Accessor bodies connect the methods that share their state")
        func accessorsConnectMethods() async throws {
            let lcom4ByType = try await lcom4ByTypeOfAccessorFixture()

            let expected = [
                "GetterReadsStored": 1,
                "ObserversCallMethods": 1,
                "LazyInitializer": 1,
                "ComputedChain": 1,
                "SubscriptGetter": 1,
                "ComputedInExtension": 1,
                "ObservableComputed": 1,
                "UnusedComputedJoins": 1,
                "ViewLikeBody": 1,
                "SetterJoins": 1,
            ]
            #expect(lcom4ByType.filter { expected.keys.contains($0.key) } == expected)
        }

        @Test("Accessors add no link and no group where state is not shared")
        func accessorsLeaveUnrelatedMethodsApart() async throws {
            let lcom4ByType = try await lcom4ByTypeOfAccessorFixture()

            let expected = [
                "GetSetShared": 1,
                "ConstantComputed": 1,
                "SeparateComputed": 2,
                "StoredOnly": 2,
                "UnusedComputedCallsMethod": 2,
                "StaticComputed": 2,
                "BodyOnly": 0,
                "OneMethodWithComputed": 1,
            ]
            #expect(lcom4ByType.filter { expected.keys.contains($0.key) } == expected)
        }

        @Test("Subscript overloads stay separate properties in LCOM4")
        func subscriptOverloadsAreSeparateProperties() async throws {
            let lcom4ByType = try await lcom4ByTypeOfAccessorFixture()

            #expect(lcom4ByType["SubscriptOverloads"] == 2)
        }

        private func lcom4ByTypeOfAccessorFixture() async throws -> [String: Int] {
            var lcom4ByType: [String: Int] = [:]
            try await withIndexStore(ofFixtures: ["lcom4_accessors"]) { sources, store in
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
