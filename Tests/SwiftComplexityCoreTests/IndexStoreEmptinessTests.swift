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

    // The layout check needs no libIndexStore, so these run on every platform
    // and without the IndexStore trait.

    @Test("A store without a units directory holds no units")
    func layoutWithoutUnitsDirectory() throws {
        try withTemporaryStore { store in
            #expect(IndexStoreLayout.hasNoUnits(at: store, formatVersion: 5))
        }
    }

    @Test("A store whose units directory is empty holds no units")
    func layoutWithEmptyUnitsDirectory() throws {
        try withTemporaryStore { store in
            try makeUnitsDirectory(in: store, formatVersion: 5)
            #expect(IndexStoreLayout.hasNoUnits(at: store, formatVersion: 5))
        }
    }

    @Test("A unit file in the units directory makes the store non-empty")
    func layoutWithUnitFile() throws {
        try withTemporaryStore { store in
            let units = try makeUnitsDirectory(in: store, formatVersion: 5)
            try Data().write(to: units.appendingPathComponent("Sample.swift.o-1SJNUR2KLQFKN"))
            #expect(IndexStoreLayout.hasNoUnits(at: store, formatVersion: 5) == false)
        }
    }

    @Test("Units of another format version do not count: libIndexStore reads its own only")
    func layoutWithUnitsOfAnotherFormatVersion() throws {
        try withTemporaryStore { store in
            let units = try makeUnitsDirectory(in: store, formatVersion: 4)
            try Data().write(to: units.appendingPathComponent("Sample.swift.o-1SJNUR2KLQFKN"))
            #expect(IndexStoreLayout.hasNoUnits(at: store, formatVersion: 5))
        }
    }

    private func withTemporaryStore(_ test: (URL) throws -> Void) throws {
        let store = FileManager.default.temporaryDirectory
            .appendingPathComponent("swift-complexity-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: store) }
        try test(store)
    }

    @discardableResult
    private func makeUnitsDirectory(in store: URL, formatVersion: Int) throws -> URL {
        let units =
            store
            .appendingPathComponent("v\(formatVersion)")
            .appendingPathComponent("units")
        try FileManager.default.createDirectory(at: units, withIntermediateDirectories: true)
        return units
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

        // The database is keyed to the store path and reused across runs. It
        // keeps the symbol names of an earlier run, so emptiness must be read
        // from the store.
        @Test("A store emptied after an earlier run is empty")
        func storeEmptiedAfterAnEarlierRun() async throws {
            try await withIndexStore(ofFixtures: [
                "lcom4_extension_types", "lcom4_extension_cross_file",
            ]) { _, store in
                do {
                    let analyzer = try ComplexityAnalyzer(indexStorePath: store)
                    #expect(analyzer.indexStoreIsEmpty == false)
                }

                for entry in try FileManager.default.contentsOfDirectory(
                    at: store, includingPropertiesForKeys: nil)
                {
                    try FileManager.default.removeItem(at: entry)
                }

                let analyzer = try ComplexityAnalyzer(indexStorePath: store)
                #expect(analyzer.indexStoreIsEmpty)
            }
        }
    #endif
}
