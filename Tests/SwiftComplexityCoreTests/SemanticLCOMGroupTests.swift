import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// The groups must be the ones `lcom4` counts, or the list would point at
    /// a split the value does not support.
    @Suite("Semantic LCOM4 groups", .tags(.integration, .calculators))
    struct SemanticLCOMGroupTests {
        private static let extensionFixtures = [
            "lcom4_extension_types", "lcom4_extension_cross_file",
        ]

        /// Expected values: see Fixtures/lcom4_extension_types.swift.
        @Test("Groups list the methods and properties of each component, largest first")
        func groupsOfIndexedType() async throws {
            let cohesions = try await cohesions(
                ofFixture: "lcom4_extension_types", indexing: Self.extensionFixtures,
                recordsContributions: true)

            let extensionOnly = try #require(cohesions["ExtensionOnly"])
            #expect(
                extensionOnly.groups == [
                    // `isReady` is computed from `api`, so it moves with the group.
                    CohesionGroup(methods: ["a()", "b()"], properties: ["api", "isReady"]),
                    CohesionGroup(methods: ["init()"], properties: []),
                    CohesionGroup(methods: ["x()"], properties: ["other"]),
                ])
            #expect(extensionOnly.groups?.count == extensionOnly.lcom4)
        }

        @Test("A type with one group has no groups to list")
        func noGroupsForCohesiveType() async throws {
            let cohesions = try await cohesions(
                ofFixture: "lcom4_extension_types", indexing: Self.extensionFixtures,
                recordsContributions: true)

            let gateway = try #require(cohesions["Gateway"])
            #expect(gateway.lcom4 == 1)
            #expect(gateway.groups == nil)
        }

        @Test("Groups are absent unless contributions are recorded")
        func noGroupsWithoutContributions() async throws {
            let cohesions = try await cohesions(
                ofFixture: "lcom4_extension_types", indexing: Self.extensionFixtures,
                recordsContributions: false)

            let extensionOnly = try #require(cohesions["ExtensionOnly"])
            #expect(extensionOnly.lcom4 == 3)
            #expect(extensionOnly.groups == nil)
        }

        /// Expected values: see Fixtures/lcom4_syntax_overloads.swift.
        @Test("The syntax fallback names methods as the index does")
        func groupsOfUnindexedType() async throws {
            // Any indexed fixture works: the analyzed one must stay unindexed.
            let cohesions = try await cohesions(
                ofFixture: "lcom4_syntax_overloads", indexing: ["lcom4_overloads"],
                recordsContributions: true)

            #expect(
                cohesions["LabelOverloads"]?.groups == [
                    CohesionGroup(methods: ["save(id:)"], properties: ["p"]),
                    CohesionGroup(methods: ["save(name:)"], properties: ["q"]),
                ])
        }

        private func cohesions(
            ofFixture name: String, indexing fixtures: [String], recordsContributions: Bool
        ) async throws -> [String: ClassCohesion] {
            var cohesions: [String: ClassCohesion] = [:]
            try await withIndexStore(ofFixtures: fixtures) { sources, store in
                let file =
                    try sources.first { $0.lastPathComponent == "\(name).swift" }
                    ?? fixtureURL(name)
                let analyzer = try ComplexityAnalyzer(
                    indexStorePath: store, recordsContributions: recordsContributions)
                let source = try String(contentsOf: file, encoding: .utf8)
                let result = try await analyzer.analyze(
                    sourceFile: Parser.parse(source: source), filePath: file.path
                )
                cohesions = Dictionary(
                    uniqueKeysWithValues: (result.classCohesions ?? []).map { ($0.name, $0) })
            }
            return cohesions
        }
    }

#endif
