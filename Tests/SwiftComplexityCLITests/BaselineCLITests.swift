import ArgumentParser
import Foundation
import Testing

@testable import SwiftComplexityCLI
@testable import SwiftComplexityCore

/// A scratch project: Swift sources under `Sources/`, baselines beside it.
private struct Workspace {
    let root: URL

    var sources: String { root.appendingPathComponent("Sources").path }

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("swift-complexity-baseline-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Sources"), withIntermediateDirectories: true)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    func write(_ contents: String, to name: String) throws {
        let url = root.appendingPathComponent("Sources").appendingPathComponent(name)
        try contents.write(to: url, atomically: true, encoding: .utf8)
    }

    func delete(_ name: String) throws {
        try FileManager.default.removeItem(
            at: root.appendingPathComponent("Sources").appendingPathComponent(name))
    }

    func analyze() async throws -> [ComplexityResult] {
        try await FileProcessor().processFiles(
            at: [sources], options: ProcessingOptions(recursive: true))
    }

    /// Writes what `--format json` prints for the sources. `keeping` drops
    /// functions the way `--threshold` does, to imitate a filtered baseline.
    func recordBaseline(
        named name: String = "baseline.json",
        keeping isKept: (FunctionComplexity) -> Bool = { _ in true }
    ) async throws -> String {
        let results = try await analyze().map {
            ComplexityResult(filePath: $0.filePath, functions: $0.functions.filter(isKept))
        }
        let json = OutputFormatter().format(
            results: results, format: .json, options: OutputOptions())
        let url = root.appendingPathComponent(name)
        try json.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }
}

/// A method whose cyclomatic complexity is `1 + branches` and whose cognitive
/// complexity is `branches`.
private func method(_ name: String, branches: Int) -> String {
    let ifs = (0..<branches)
        .map { "        if flags[\($0)] { count += 1 }" }
        .joined(separator: "\n")
    return """
            func \(name)(flags: [Bool]) -> Int {
                var count = 0
        \(ifs)
                return count
            }
        """
}

private func type(_ name: String, _ methods: String...) -> String {
    "struct \(name) {\n" + methods.joined(separator: "\n\n") + "\n}\n"
}

/// Whether the command exits with a failure code.
private func fails(_ arguments: [String]) async throws -> Bool {
    let command = try ComplexityCommand.parse(arguments)
    do {
        try await command.run()
        return false
    } catch is ExitCode {
        return true
    }
}

@Suite("CLI baseline comparison", .tags(.cli, .integration))
struct CLIBaselineTests {

    /// parse and layout violate a threshold of 15, small does not.
    private func legacyWorkspace(parseBranches: Int = 17) throws -> Workspace {
        let workspace = try Workspace()
        try workspace.write(
            type("Parser", method("parse", branches: parseBranches), method("small", branches: 2)),
            to: "Parser.swift")
        try workspace.write(type("Layout", method("layout", branches: 19)), to: "Layout.swift")
        return workspace
    }

    private func arguments(_ workspace: Workspace, baseline: String) -> [String] {
        [workspace.sources, "--recursive", "--threshold", "15", "--baseline", baseline]
    }

    @Test("--baseline is parsed and defaults to nil")
    func parsesOption() throws {
        #expect(try ComplexityCommand.parse(["Sources"]).baseline == nil)
        let command = try ComplexityCommand.parse(["Sources", "--baseline", "before.json"])
        #expect(command.baseline == "before.json")
    }

    @Test("Existing violations pass against a baseline of the same code")
    func unchangedCodePasses() async throws {
        let workspace = try legacyWorkspace()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline()

        #expect(try await fails([workspace.sources, "--recursive", "--threshold", "15"]))
        #expect(try await !fails(arguments(workspace, baseline: baseline)))
    }

    @Test("A violation that got worse fails")
    func worsenedFunctionFails() async throws {
        let workspace = try legacyWorkspace()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline()

        try workspace.write(
            type("Parser", method("parse", branches: 18), method("small", branches: 2)),
            to: "Parser.swift")

        #expect(try await fails(arguments(workspace, baseline: baseline)))
    }

    @Test("A violation that improved but still violates passes")
    func improvedFunctionPasses() async throws {
        let workspace = try legacyWorkspace()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline()

        try workspace.write(
            type("Parser", method("parse", branches: 16), method("small", branches: 2)),
            to: "Parser.swift")

        #expect(try await !fails(arguments(workspace, baseline: baseline)))
    }

    @Test("A new violating function fails")
    func newFunctionFails() async throws {
        let workspace = try legacyWorkspace()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline()

        try workspace.write(type("Renderer", method("render", branches: 15)), to: "Renderer.swift")

        #expect(try await fails(arguments(workspace, baseline: baseline)))
    }

    @Test("A rise below the threshold passes")
    func riseBelowThresholdPasses() async throws {
        let workspace = try legacyWorkspace()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline()

        try workspace.write(
            type("Parser", method("parse", branches: 17), method("small", branches: 9)),
            to: "Parser.swift")

        #expect(try await !fails(arguments(workspace, baseline: baseline)))
    }

    @Test("A missing baseline file fails before analysis")
    func missingBaselineFails() async throws {
        let workspace = try legacyWorkspace(parseBranches: 2)
        defer { workspace.remove() }
        try workspace.delete("Layout.swift")
        let missing = workspace.root.appendingPathComponent("nope.json").path

        #expect(try await fails(arguments(workspace, baseline: missing)))
    }

    @Test("A baseline that is not a report fails")
    func invalidBaselineFails() async throws {
        let workspace = try legacyWorkspace(parseBranches: 2)
        defer { workspace.remove() }
        try workspace.delete("Layout.swift")
        let invalid = workspace.root.appendingPathComponent("invalid.json")
        try "not json".write(to: invalid, atomically: true, encoding: .utf8)

        #expect(try await fails(arguments(workspace, baseline: invalid.path)))
    }

    @Test("--baseline without any threshold fails")
    func baselineWithoutThresholdFails() async throws {
        let workspace = try legacyWorkspace(parseBranches: 2)
        defer { workspace.remove() }
        try workspace.delete("Layout.swift")
        let baseline = try await workspace.recordBaseline()

        #expect(try await !fails([workspace.sources, "--recursive"]))
        #expect(try await fails([workspace.sources, "--recursive", "--baseline", baseline]))
    }

    @Test("A threshold from a config file is enough")
    func thresholdFromConfig() async throws {
        let workspace = try legacyWorkspace()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline()
        let config = workspace.root.appendingPathComponent("config.yml")
        try "defaultThreshold: 15\n".write(to: config, atomically: true, encoding: .utf8)
        let arguments = [
            workspace.sources, "--recursive", "--config", config.path, "--baseline", baseline,
        ]

        #expect(try await !fails(arguments))

        try workspace.write(
            type("Parser", method("parse", branches: 18), method("small", branches: 2)),
            to: "Parser.swift")
        #expect(try await fails(arguments))
    }

    @Test("A baseline recorded in another directory is matched")
    func baselineFromAnotherCheckout() async throws {
        let base = try legacyWorkspace()
        let head = try legacyWorkspace()
        defer {
            base.remove()
            head.remove()
        }
        let baseline = try await base.recordBaseline()

        #expect(try await !fails(arguments(head, baseline: baseline)))

        try head.write(
            type("Parser", method("parse", branches: 18), method("small", branches: 2)),
            to: "Parser.swift")
        #expect(try await fails(arguments(head, baseline: baseline)))
    }

    @Test("A baseline that holds only violations works")
    func filteredBaseline() async throws {
        let workspace = try legacyWorkspace()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline {
            $0.cyclomaticComplexity >= 15 || $0.cognitiveComplexity >= 15
        }

        #expect(try await !fails(arguments(workspace, baseline: baseline)))

        try workspace.write(
            type("Parser", method("parse", branches: 17), method("small", branches: 15)),
            to: "Parser.swift")
        #expect(try await fails(arguments(workspace, baseline: baseline)))
    }

    @Test("--cognitive-only ignores a rise in cyclomatic complexity")
    func metricSelection() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        // A switch raises cyclomatic complexity per case but cognitive only once.
        func switchSource(cases: Int) -> String {
            let body = (0..<cases).map { "        case \($0): return \($0)" }.joined(
                separator: "\n")
            return """
                func pick(_ value: Int) -> Int {
                    switch value {
                \(body)
                    default: return -1
                    }
                }
                """
        }
        try workspace.write(switchSource(cases: 16), to: "Pick.swift")
        let baseline = try await workspace.recordBaseline()
        try workspace.write(switchSource(cases: 20), to: "Pick.swift")

        #expect(try await fails(arguments(workspace, baseline: baseline)))
        #expect(try await !fails(arguments(workspace, baseline: baseline) + ["--cognitive-only"]))
    }

    @Test("Every output format runs with a baseline")
    func allFormatsRun() async throws {
        let workspace = try legacyWorkspace()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline()
        try workspace.write(
            type("Parser", method("parse", branches: 18), method("small", branches: 2)),
            to: "Parser.swift")

        for format in ["text", "json", "xml", "xcode", "sarif"] {
            #expect(
                try await fails(arguments(workspace, baseline: baseline) + ["--format", format]))
        }
    }
}

@Suite("CLI baseline scenarios", .tags(.cli, .integration))
struct CLIBaselineScenarioTests {

    private func threeViolations() throws -> Workspace {
        let workspace = try Workspace()
        try workspace.write(
            type("Parser", method("parse", branches: 17), method("small", branches: 2)),
            to: "Parser.swift")
        try workspace.write(type("Layout", method("layout", branches: 19)), to: "Layout.swift")
        try workspace.write(type("Renderer", method("render", branches: 15)), to: "Renderer.swift")
        return workspace
    }

    /// The functions the command would print, by name.
    private func reported(_ workspace: Workspace, baseline: String) async throws -> [String] {
        let command = try ComplexityCommand.parse([workspace.sources, "--threshold", "15"])
        let results = try await workspace.analyze()
        let recorded = try BaselineFile.decode(
            from: Data(contentsOf: URL(fileURLWithPath: baseline)))
        let comparison = BaselineComparator.compare(
            current: results, baseline: recorded, fallbackThreshold: 15)
        return command.filterByThreshold(
            results: results, threshold: 15, configuration: .empty,
            metrics: SuppressedMetric.functionLevel, comparison: comparison
        ).flatMap(\.functions).map(\.name).sorted()
    }

    private func arguments(_ workspace: Workspace, baseline: String) -> [String] {
        [workspace.sources, "--recursive", "--threshold", "15", "--baseline", baseline]
    }

    @Test("A committed baseline: pass, fail on a regression, pass again once re-recorded")
    func committedBaseline() async throws {
        let workspace = try threeViolations()
        defer { workspace.remove() }
        let baseline = try await workspace.recordBaseline()

        #expect(try await !fails(arguments(workspace, baseline: baseline)))
        #expect(try await reported(workspace, baseline: baseline).isEmpty)

        try workspace.write(type("Layout", method("layout", branches: 20)), to: "Layout.swift")
        #expect(try await fails(arguments(workspace, baseline: baseline)))
        #expect(try await reported(workspace, baseline: baseline) == ["layout"])

        let updated = try await workspace.recordBaseline()
        #expect(updated == baseline)
        #expect(try await !fails(arguments(workspace, baseline: baseline)))
    }

    @Test("Against the base branch: a move passes, a regression fails")
    func comparedWithBaseBranch() async throws {
        let base = try threeViolations()
        let head = try threeViolations()
        defer {
            base.remove()
            head.remove()
        }
        let baseline = try await base.recordBaseline()

        try head.write(type("Parser", method("small", branches: 2)), to: "Parser.swift")
        try head.write(
            "extension Parser {\n" + method("parse", branches: 17) + "\n}\n",
            to: "Parser+Parsing.swift")
        #expect(try await !fails(arguments(head, baseline: baseline)))
        #expect(try await reported(head, baseline: baseline).isEmpty)

        try head.write(type("Renderer", method("render", branches: 16)), to: "Renderer.swift")
        #expect(try await fails(arguments(head, baseline: baseline)))
        #expect(try await reported(head, baseline: baseline) == ["render"])
    }
}
