import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

private func analyze(_ source: String, recordsContributions: Bool = true) async throws
    -> [String: FunctionComplexity]
{
    let analyzer = try ComplexityAnalyzer(recordsContributions: recordsContributions)
    let result = try await analyzer.analyze(
        sourceFile: Parser.parse(source: source), filePath: "test.swift")
    return Dictionary(
        result.functions.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
}

/// `Bundle.urls(forResourcesWithExtension:subdirectory:)` returns `[NSURL]`
/// on Linux, so the fixture directory is listed through `FileManager`.
func fixtureSwiftFiles() throws -> [URL] {
    let anyFixture = try #require(
        Bundle.module.url(
            forResource: "simple_function", withExtension: "swift", subdirectory: "Fixtures"))
    return try FileManager.default.contentsOfDirectory(
        at: anyFixture.deletingLastPathComponent(), includingPropertiesForKeys: nil
    )
    .filter { $0.pathExtension == "swift" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
}

private func summary(_ contributions: [ComplexityContribution]) -> [String] {
    contributions.map {
        "\($0.location.line) \($0.construct.rawValue) +\($0.points)"
            + ($0.nesting.map { " n\($0)" } ?? "")
    }
}

@Suite("Contributions", .tags(.unit, .calculators))
struct ContributionTests {
    @Test("Points add up to both values in every fixture, and the values do not change")
    func sumsMatchInFixtures() async throws {
        let fixtures = try fixtureSwiftFiles()
        #expect(!fixtures.isEmpty)

        for url in fixtures {
            let source = try String(contentsOf: url, encoding: .utf8)
            let plain = try await ComplexityAnalyzer().analyze(
                sourceFile: Parser.parse(source: source), filePath: url.lastPathComponent)
            let explained = try await ComplexityAnalyzer(recordsContributions: true).analyze(
                sourceFile: Parser.parse(source: source), filePath: url.lastPathComponent)

            #expect(plain.functions.count == explained.functions.count)
            for (before, after) in zip(plain.functions, explained.functions) {
                let label = "\(url.lastPathComponent) \(after.name)"
                #expect(before.contributions == nil, "\(label)")
                #expect(before.cyclomaticComplexity == after.cyclomaticComplexity, "\(label)")
                #expect(before.cognitiveComplexity == after.cognitiveComplexity, "\(label)")

                let breakdown = try #require(after.contributions, "\(label)")
                #expect(
                    1 + breakdown.cyclomatic.reduce(0) { $0 + $1.points }
                        == after.cyclomaticComplexity, "\(label)")
                #expect(
                    breakdown.cognitive.reduce(0) { $0 + $1.points }
                        == after.cognitiveComplexity, "\(label)")
            }
        }
    }

    @Test("Cognitive contributions carry the nesting part of their points")
    func cognitiveNesting() async throws {
        let functions = try await analyze(
            """
            func f(items: [String]) {
                for item in items {
                    if item.isEmpty {
                        continue
                    } else if item.count > 3 {
                        print(item)
                    } else {
                        print(item.isEmpty ? 1 : 2)
                    }
                }
            }
            """)
        let breakdown = try #require(functions["f"]?.contributions)
        #expect(
            summary(breakdown.cognitive) == [
                "2 for +1 n0", "3 if +2 n1", "5 else if +1 n0", "7 else +1 n0", "8 ?: +2 n1",
            ])
        #expect(functions["f"]?.cognitiveComplexity == 7)
    }

    @Test("Cyclomatic contributions count each condition and the where clause")
    func cyclomaticConstructs() async throws {
        let functions = try await analyze(
            """
            func f(a: Int?, b: Int?, xs: [Int]) -> Int {
                guard let a, let b else { return 0 }
                for x in xs where x > 0 {
                    switch x {
                    case 1, 2: return a
                    default: break
                    }
                }
                return a > 0 && b > 0 ? a : (xs.first ?? b)
            }
            """)
        let breakdown = try #require(functions["f"]?.contributions)
        #expect(
            summary(breakdown.cyclomatic) == [
                "2 guard +2", "3 for +1", "3 where +1", "5 case +1", "9 && +1", "9 ?: +1",
                "9 ?? +1",
            ])
        #expect(functions["f"]?.cyclomaticComplexity == 9)
    }

    @Test("Only the first logical operator of a sequence is missing from cognitive")
    func cognitiveLogicalSequence() async throws {
        let functions = try await analyze(
            """
            func f(a: Bool, b: Bool, c: Bool) -> Bool {
                return a && b && c
            }
            """)
        let breakdown = try #require(functions["f"]?.contributions)
        #expect(summary(breakdown.cognitive) == ["2 && +1 n0"])
        #expect(breakdown.cognitive.first?.location.column == 19)
    }

    @Test("#if keeps the contributions of its most complex clause only")
    func conditionalCompilation() async throws {
        let functions = try await analyze(
            """
            func f(x: Int) {
                if x > 0 { print(x) }
                #if DEBUG
                    if x > 1 { print(x) }
                #else
                    if x > 2 { if x > 3 { print(x) } }
                #endif
                while x > 9 {}
            }
            """)
        let breakdown = try #require(functions["f"]?.contributions)
        #expect(
            summary(breakdown.cognitive) == [
                "2 if +1 n0", "6 if +1 n0", "6 if +2 n1", "8 while +1 n0",
            ])
        #expect(summary(breakdown.cyclomatic) == ["2 if +1", "6 if +1", "6 if +1", "8 while +1"])
    }

    @Test("A nested function's constructs are not attributed to the enclosing function")
    func nestedFunction() async throws {
        let functions = try await analyze(
            """
            func outer(x: Int) {
                func inner() {
                    if x > 0 { print(x) }
                }
                inner()
            }
            """)
        #expect(functions["outer"]?.contributions?.cognitive.isEmpty == true)
        #expect(summary(functions["inner"]?.contributions?.cognitive ?? []) == ["3 if +1 n0"])
    }

    @Test("Without recording, the JSON has no contributions key")
    func jsonUnchangedByDefault() async throws {
        let source = "func f(x: Int) { if x > 0 { print(x) } }"
        let plain = try await ComplexityAnalyzer().analyze(
            sourceFile: Parser.parse(source: source), filePath: "test.swift")
        let explained = try await ComplexityAnalyzer(recordsContributions: true).analyze(
            sourceFile: Parser.parse(source: source), filePath: "test.swift")
        let formatter = OutputFormatter()

        let plainJSON = formatter.format(results: [plain], format: .json, options: OutputOptions())
        #expect(!plainJSON.contains("contributions"))
        #expect(
            !formatter.format(results: [plain], format: .xml, options: OutputOptions())
                .contains("contribution"))
        #expect(
            !formatter.format(results: [plain], format: .text, options: OutputOptions())
                .contains("Contributions"))

        let explainedJSON = formatter.format(
            results: [explained], format: .json, options: OutputOptions())
        #expect(explainedJSON.contains("\"contributions\""))
        #expect(
            formatter.format(results: [explained], format: .xml, options: OutputOptions())
                .contains(
                    "<contribution construct=\"if\" line=\"1\" column=\"18\" points=\"1\" nesting=\"0\"/>"
                ))
    }

    @Test("Text output lists the lines and marks the metric that reached the threshold")
    func textOutput() async throws {
        let source = """
            func f(xs: [Int]) {
                for x in xs {
                    if x > 0 { print(x) }
                }
            }
            """
        let result = try await ComplexityAnalyzer(recordsContributions: true).analyze(
            sourceFile: Parser.parse(source: source), filePath: "test.swift")
        let text = OutputFormatter().format(
            results: [result], format: .text, options: OutputOptions(threshold: 3))

        #expect(text.contains("f (line 1)"))
        #expect(text.contains("  cognitive 3, 1 from nesting (threshold 3 reached)"))
        #expect(text.contains("    3:9      if      +2 (nesting 1)"))
        #expect(text.contains("  cyclomatic 3, 1 is the base value (threshold 3 reached)"))

        let cognitiveOnly = OutputFormatter().format(
            results: [result], format: .text,
            options: OutputOptions(showCognitiveOnly: true, threshold: 4))
        #expect(cognitiveOnly.contains("  cognitive 3, 1 from nesting\n"))
        #expect(!cognitiveOnly.contains("cyclomatic 3"))
    }
}
