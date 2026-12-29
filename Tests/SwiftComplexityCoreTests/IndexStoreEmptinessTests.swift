import Foundation
import Testing

@testable import SwiftComplexityCore

@Suite("Empty index store detection", .tags(.unit))
struct IndexStoreEmptinessTests {

    @Test("An analyzer without an index store does not report an empty one")
    func noStore() throws {
        let analyzer = try ComplexityAnalyzer()
        #expect(analyzer.indexStoreIsEmpty == false)
    }

    @Test("The warning names the path and both places swift build writes to")
    func warningText() {
        let warning = IndexStoreGuidance.emptyStoreWarning(path: "some/store")
        #expect(warning.contains("'some/store'"))
        #expect(warning.contains(".build/out"))
        #expect(warning.contains(".build/debug/index/store"))
    }

    #if IndexStore && os(macOS)
        @Test("A directory no build has written to is an empty store")
        func emptyDirectory() throws {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("swift-complexity-tests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }

            let analyzer = try ComplexityAnalyzer(indexStorePath: directory)
            #expect(analyzer.indexStoreIsEmpty)
        }

        @Test("A store with indexed sources is not empty")
        func indexedStore() async throws {
            try await withIndexStore(ofFixtures: [
                "lcom4_extension_types", "lcom4_extension_cross_file",
            ]) { _, store in
                let analyzer = try ComplexityAnalyzer(indexStorePath: store)
                #expect(analyzer.indexStoreIsEmpty == false)
            }
        }
    #endif
}
