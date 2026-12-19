import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// A type resolves to its own index symbol by declaration site, never by name.
    @Suite("Semantic LCOM4 type resolution", .tags(.integration, .calculators))
    struct SemanticLCOMTypeResolutionTests {

        private static let indexed = ["lcom4_duplicate_names", "lcom4_duplicate_names_top_level"]

        /// Expected values: see each fixture.
        @Test(
            "Types sharing a name each get their own LCOM4",
            arguments: [
                ("lcom4_duplicate_names", [2, 3]),
                ("lcom4_duplicate_names_top_level", [1]),
            ]
        )
        func sameNameTypesResolveByDeclaration(fixture: String, expected: [Int]) async throws {
            try await withIndex { store in
                let source = try fixtureURL(fixture)
                #expect(try await lcom4OfStates(in: source, store: store) == expected)
            }
        }

        /// Unindexed type must not borrow a same-named indexed one.
        @Test("Unindexed type falls back to syntax despite a same-named indexed type")
        func unindexedTypeFallsBackToSyntax() async throws {
            try await withIndex { store in
                let source = try fixtureURL("lcom4_duplicate_names_unindexed")
                #expect(try await lcom4OfStates(in: source, store: store) == [4])
            }
        }

        /// LCOM4 of every type named `State` in `file`, in declaration order.
        private func lcom4OfStates(in file: URL, store: URL) async throws -> [Int] {
            let analyzer = try ComplexityAnalyzer(indexStorePath: store)
            let source = try String(contentsOf: file, encoding: .utf8)
            let result = try await analyzer.analyze(
                sourceFile: Parser.parse(source: source),
                filePath: file.path
            )
            return (result.classCohesions ?? [])
                .filter { $0.name == "State" }
                .sorted { $0.location.line < $1.location.line }
                .map(\.lcom4)
        }

        /// Indexes the fixtures into a temp directory, removed afterwards.
        private func withIndex(_ test: (_ store: URL) async throws -> Void) async throws {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("swift-complexity-tests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true
            )
            defer { try? FileManager.default.removeItem(at: directory) }

            let sources = try Self.indexed.map(fixtureURL)
            try await test(try buildIndexStore(of: sources, in: directory))
        }
    }

#endif
