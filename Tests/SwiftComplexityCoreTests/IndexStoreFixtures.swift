import Foundation
import Testing

// Shared by the index-backed LCOM4 suites.
// macOS-only: Linux needs --toolchain-path, and the index is built with `xcrun swiftc`.
#if IndexStore && os(macOS)

    /// Bundled fixture in `Fixtures/`.
    func fixtureURL(_ name: String) throws -> URL {
        try #require(
            Bundle.module.url(forResource: name, withExtension: "swift", subdirectory: "Fixtures"),
            "fixture \(name).swift must be bundled"
        )
    }

    /// Indexes `sources` into `directory/store`, independent of SwiftPM's build layout.
    /// Per-file `-c`: one index unit per file. `-typecheck`/`-wmo` write one
    /// unit, so IndexStoreDB would see only one file.
    func buildIndexStore(of sources: [URL], in directory: URL) throws -> URL {
        try buildIndexStore(ofModules: [("LCOM4Fixture", sources)], in: directory)
    }

    /// Indexes modules in order into one `directory/store`; each can `@testable import` earlier ones.
    func buildIndexStore(
        ofModules modules: [(name: String, sources: [URL])], in directory: URL
    ) throws -> URL {
        let store = directory.appendingPathComponent("store")
        for module in modules {
            try runSwiftc(
                [
                    "-c", "-module-name", module.name, "-enable-testing",
                    "-emit-module", "-emit-module-path",
                    directory.appendingPathComponent("\(module.name).swiftmodule").path,
                    "-I", directory.path,
                    "-index-store-path", store.path, "-index-ignore-system-modules",
                ] + module.sources.map(\.path),
                in: directory
            )
        }
        return store
    }

    private func runSwiftc(_ arguments: [String], in directory: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.currentDirectoryURL = directory
        process.arguments = ["swiftc"] + arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        // Drain first: a full pipe blocks swiftc.
        let log = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "swiftc failed:\n\(log)")
    }

    /// Indexes the named fixtures into a fresh temporary directory, removed afterwards.
    func withIndexStore(
        ofFixtures names: [String],
        _ test: (_ sources: [URL], _ store: URL) async throws -> Void
    ) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swift-complexity-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let sources = try names.map(fixtureURL)
        try await test(sources, try buildIndexStore(of: sources, in: directory))
    }

#endif
