import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// Extensions from other modules count unless their file is excluded.
    @Suite("Semantic LCOM4 with extensions in other modules", .tags(.integration, .calculators))
    struct SemanticLCOMOtherModuleTests {

        @Test(
            "Extensions from other modules count unless their file is excluded",
            arguments: [
                ([String](), 2, 2),
                (["/lcom4_other_module_extension\\.swift$"], 1, 1),
            ]
        )
        func otherModuleExtensions(
            excludePatterns: [String], lcom4: Int, methods: Int
        ) async throws {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("swift-complexity-tests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true
            )
            defer { try? FileManager.default.removeItem(at: directory) }

            let type = try fixtureURL("lcom4_other_module_type")
            let store = try buildIndexStore(
                ofModules: [
                    ("LCOM4Fixture", [type]),
                    ("LCOM4FixtureTests", [try fixtureURL("lcom4_other_module_extension")]),
                ],
                in: directory
            )

            let analyzer = try ComplexityAnalyzer(
                indexStorePath: store, excludePatterns: excludePatterns
            )
            let source = try String(contentsOf: type, encoding: .utf8)
            let result = try await analyzer.analyze(
                sourceFile: Parser.parse(source: source), filePath: type.path
            )
            let cohesion = try #require(result.classCohesions?.first { $0.name == "Client" })

            #expect(cohesion.lcom4 == lcom4)
            #expect(cohesion.methodCount == methods)
        }
    }

#endif
