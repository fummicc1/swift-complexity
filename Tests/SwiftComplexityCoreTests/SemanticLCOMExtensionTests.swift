import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// Extension methods are children of the extension symbol in the index,
    /// yet must count as members of the extended type.
    @Suite("Semantic LCOM4 with extensions", .tags(.integration, .calculators))
    struct SemanticLCOMExtensionTests {

        private static let fixtures = ["lcom4_extension_types", "lcom4_extension_cross_file"]

        /// Expected values: see Fixtures/lcom4_extension_types.swift.
        @Test(
            "Extension methods join the type's method graph",
            arguments: [
                ("Gateway", 1),
                ("SameFileGateway", 1),
                ("ExtensionOnly", 3),
            ]
        )
        func extensionMethodsAreMembers(typeName: String, expected: Int) async throws {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("swift-complexity-tests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true
            )
            defer { try? FileManager.default.removeItem(at: directory) }

            let sources = try Self.fixtures.map(fixtureURL)
            let store = try buildIndexStore(of: sources, in: directory)

            let calculator = try SemanticLCOMCalculator(indexStorePath: store)
            let source = try String(contentsOf: sources[0], encoding: .utf8)
            let types = NominalTypeDetector().detectTypes(in: Parser.parse(source: source))
            let detected = try #require(types.first { $0.name == typeName })

            #expect(try await calculator.calculate(for: detected, in: sources[0].path) == expected)
        }
    }

#endif
