import Foundation
import Testing

@testable import SwiftComplexityCore

@Suite("Baseline path matching", .tags(.unit))
struct PathMatcherTests {

    @Test("Identical paths match")
    func identicalPaths() {
        #expect(PathMatcher.match(current: ["/r/S/A.swift"], baseline: ["/r/S/A.swift"]) == [0: 0])
    }

    @Test("Paths that differ only in their leading directories match")
    func differentPrefix() {
        let pairs = PathMatcher.match(
            current: ["/ci/head/S/A.swift"], baseline: ["/ci/base/S/A.swift"])
        #expect(pairs == [0: 0])
    }

    @Test("Files with the same name are told apart by their parent directories")
    func sameFileNameDistinguishedBySuffix() {
        let pairs = PathMatcher.match(
            current: ["/h/Sources/A/X.swift", "/h/Tests/A/X.swift"],
            baseline: ["/b/Tests/A/X.swift", "/b/Sources/A/X.swift"])
        #expect(pairs == [0: 1, 1: 0])
    }

    @Test("A current file with two equally good baseline candidates stays unmatched")
    func tiedBaselineCandidates() {
        let pairs = PathMatcher.match(
            current: ["/h/X.swift"], baseline: ["/b/A/X.swift", "/b/B/X.swift"])
        #expect(pairs.isEmpty)
    }

    @Test("Two current files that share their best baseline candidate stay unmatched")
    func tiedCurrentCandidates() {
        let pairs = PathMatcher.match(
            current: ["/h/A/X.swift", "/h/B/X.swift"], baseline: ["/b/X.swift"])
        #expect(pairs.isEmpty)
    }

    @Test("Different file names never match")
    func differentFileNames() {
        #expect(PathMatcher.match(current: ["/r/A.swift"], baseline: ["/r/B.swift"]).isEmpty)
    }

    @Test("Dot and empty components are ignored")
    func dotAndEmptyComponents() {
        #expect(PathMatcher.components("/r/./S//A.swift") == ["r", "S", "A.swift"])
        let pairs = PathMatcher.match(
            current: ["/r/./S//A.swift", "/r/./T//A.swift"],
            baseline: ["/r/T/A.swift", "/r/S/A.swift"])
        #expect(pairs == [0: 1, 1: 0])
    }

    @Test("Parent references cancel the preceding component")
    func parentReferences() {
        #expect(PathMatcher.components("/r/T/../S/A.swift") == ["r", "S", "A.swift"])
        #expect(PathMatcher.components("../S/A.swift") == ["..", "S", "A.swift"])
    }

    @Test("A relative path matches an absolute one")
    func relativeAndAbsolute() {
        let pairs = PathMatcher.match(
            current: ["Sources/A.swift"], baseline: ["/b/Sources/A.swift"])
        #expect(pairs == [0: 0])
    }

    @Test("An empty baseline matches nothing")
    func emptyBaseline() {
        #expect(PathMatcher.match(current: ["/r/A.swift"], baseline: []).isEmpty)
        #expect(PathMatcher.match(current: [], baseline: ["/r/A.swift"]).isEmpty)
    }

    @Test("A file moved to another directory matches when its name is unique")
    func movedFile() {
        let pairs = PathMatcher.match(current: ["/h/New/X.swift"], baseline: ["/b/Old/X.swift"])
        #expect(pairs == [0: 0])
    }

    @Test("Baseline paths that point nowhere or outside the project are only compared")
    func untrustedBaselinePaths() {
        let pairs = PathMatcher.match(
            current: ["/r/A.swift"],
            baseline: ["/nonexistent/A.swift", "../../etc/passwd"])
        #expect(pairs == [0: 0])
    }
}

@Suite("Baseline file decoding", .tags(.unit, .models))
struct BaselineFileTests {

    private func decode(_ json: String) throws -> BaselineFile {
        try BaselineFile.decode(from: Data(json.utf8))
    }

    private let summary = """
        {"totalFunctions":1,"averageCyclomaticComplexity":20,"averageCognitiveComplexity":5,\
        "maxCyclomaticComplexity":20,"maxCognitiveComplexity":5,\
        "totalCyclomaticComplexity":20,"totalCognitiveComplexity":5}
        """

    @Test("A report with toolVersion decodes")
    func currentShape() throws {
        let output = OutputFormatter().format(
            results: [file("/r/A.swift", f(cyclomatic: 20, cognitive: 5))],
            format: .json, options: OutputOptions())

        let baseline = try decode(output)

        #expect(baseline.toolVersion == SwiftComplexityVersion.current)
        #expect(baseline.files.map(\.filePath) == ["/r/A.swift"])
        #expect(
            baseline
                == BaselineFile(
                    toolVersion: SwiftComplexityVersion.current,
                    results: [file("/r/A.swift", f(cyclomatic: 20, cognitive: 5))]))
    }

    @Test("A report written by 1.7.0 decodes without a version")
    func version170Shape() throws {
        let url = try #require(
            Bundle.module.url(
                forResource: "v1_7_0_output", withExtension: "json",
                subdirectory: "Fixtures/baseline"))

        let baseline = try BaselineFile.decode(from: Data(contentsOf: url))

        #expect(baseline.toolVersion == nil)
        #expect(baseline.files.map(\.filePath) == ["/fixture/legacy_violations.swift"])
        let values = baseline.files.flatMap(\.functions).map {
            [$0.signature, String($0.cyclomaticComplexity), String($0.cognitiveComplexity)]
        }
        #expect(
            values == [
                ["func parse(_ input: Int)  -> Int", "18", "17"],
                ["func layout(_ width: Int)  -> Int", "20", "19"],
                ["func render(_ value: Int)  -> Int", "16", "15"],
                ["func small(_ value: Int)  -> Int", "3", "2"],
                ["func tiny()  -> Int", "1", "0"],
            ])
        #expect(baseline.files.first?.functions.first?.enclosingTypeName == "LegacyParser")
    }

    @Test("Functions without endLocation and enclosingTypeName decode")
    func functionWithoutOptionalKeys() throws {
        let baseline = try decode(
            """
            {"files":[{"filePath":"/r/A.swift","summary":\(summary),"functions":[\
            {"name":"s","signature":"func s()","cyclomaticComplexity":20,\
            "cognitiveComplexity":5,"location":{"line":1,"column":1}}]}]}
            """)

        let function = try #require(baseline.files.first?.functions.first)
        #expect(function.enclosingTypeName == nil)
        #expect(function.cyclomaticComplexity == 20)
    }

    @Test("Only the fields the comparison reads are required")
    func fieldsOutsideTheComparison() throws {
        let baseline = try decode(
            """
            {"files":[{"filePath":"/r/A.swift","functions":[\
            {"signature":"func s()","cyclomaticComplexity":20,"cognitiveComplexity":5,\
            "location":"somewhere"}]}]}
            """)

        #expect(
            baseline
                == BaselineFile(
                    toolVersion: nil,
                    files: [
                        .init(
                            filePath: "/r/A.swift",
                            functions: [
                                .init(
                                    signature: "func s()", enclosingTypeName: nil,
                                    cyclomaticComplexity: 20, cognitiveComplexity: 5)
                            ])
                    ]))
    }

    @Test("Unknown keys are ignored")
    func unknownKeys() throws {
        let baseline = try decode(
            #"{"baselineComparison":{"newCount":1},"files":[],"toolVersion":"1.9.0","x":[1]}"#)
        #expect(baseline.toolVersion == "1.9.0")
        #expect(baseline.files.isEmpty)
    }

    @Test(
        "Input that is not a complexity report is rejected",
        arguments: [
            "not json",
            "{}",
            #"{"version":"2.1.0","runs":[{"results":[]}]}"#,
            #"{"files":"nope"}"#,
            #"{"files":[{"filePath":"/r/A.swift","functions":[{"signature":"func s()"}]}]}"#,
            "[]",
            "",
        ])
    func rejectsOtherInput(_ json: String) {
        #expect(throws: BaselineFileError.notAComplexityReport) {
            try BaselineFile.decode(from: Data(json.utf8))
        }
    }

    @Test("A report without files decodes as empty")
    func emptyReport() throws {
        let baseline = try decode(#"{"files":[]}"#)
        #expect(baseline.files.isEmpty)
        #expect(baseline.toolVersion == nil)
    }
}

private typealias Change = BaselineComparison.Change

/// Compares two versions of the same file unless the cases say otherwise.
private func compare(
    recorded: [ComplexityResult],
    current: [ComplexityResult],
    threshold: Int? = 15,
    configuration: ThresholdConfiguration = .empty,
    metrics: Set<SuppressedMetric> = SuppressedMetric.functionLevel,
    baselineVersion: String? = nil
) -> BaselineComparison {
    BaselineComparator.compare(
        current: current,
        baseline: BaselineFile(toolVersion: baselineVersion, results: recorded),
        configuration: configuration,
        fallbackThreshold: threshold,
        metrics: metrics)
}

private func compare(
    recorded: [FunctionComplexity], current: [FunctionComplexity], threshold: Int? = 15
) -> BaselineComparison {
    compare(
        recorded: [ComplexityResult(filePath: "/r/A.swift", functions: recorded)],
        current: [ComplexityResult(filePath: "/r/A.swift", functions: current)],
        threshold: threshold)
}

private func counts(_ comparison: BaselineComparison) -> [Int] {
    [comparison.newCount, comparison.worsenedCount, comparison.toleratedCount]
}

@Suite("Baseline classification", .tags(.unit))
struct BaselineClassificationTests {

    @Test("An unchanged violation is tolerated")
    func unchanged() {
        let comparison = compare(
            recorded: [f(cyclomatic: 20, cognitive: 5)], current: [f(cyclomatic: 20, cognitive: 5)])
        #expect(counts(comparison) == [0, 0, 1])
        #expect(comparison.regressions.isEmpty)
    }

    @Test("A violation that rose is worsened and carries the recorded value")
    func worsened() throws {
        let comparison = compare(
            recorded: [f(cyclomatic: 18, cognitive: 5)], current: [f(cyclomatic: 23, cognitive: 5)])
        #expect(counts(comparison) == [0, 1, 0])
        let regression = try #require(comparison.regressions.first)
        #expect(regression.changes == [.cyclomatic: Change.worsened(previous: 18)])
        #expect(regression.filePath == "/r/A.swift")
    }

    @Test("A violation that improved but still violates is tolerated")
    func improvedButStillViolating() {
        let comparison = compare(
            recorded: [f(cyclomatic: 23, cognitive: 5)], current: [f(cyclomatic: 22, cognitive: 5)])
        #expect(counts(comparison) == [0, 0, 1])
    }

    @Test("A function that crossed the threshold is new and carries the recorded value")
    func crossedThreshold() {
        let comparison = compare(
            recorded: [f(cyclomatic: 8, cognitive: 5)], current: [f(cyclomatic: 16, cognitive: 5)])
        #expect(counts(comparison) == [1, 0, 0])
        #expect(comparison.regressions.first?.changes == [.cyclomatic: Change.new(previous: 8)])
    }

    @Test("A rise below the threshold is ignored")
    func riseBelowThreshold() {
        let comparison = compare(
            recorded: [f(cyclomatic: 5, cognitive: 5)], current: [f(cyclomatic: 9, cognitive: 5)])
        #expect(counts(comparison) == [0, 0, 0])
    }

    @Test("A violating function missing from the baseline is new without a recorded value")
    func missingFromBaseline() {
        let comparison = compare(recorded: [], current: [f(cyclomatic: 20, cognitive: 5)])
        #expect(counts(comparison) == [1, 0, 0])
        #expect(comparison.regressions.first?.changes == [.cyclomatic: Change.new(previous: nil)])
    }

    @Test("A function that only the baseline has is ignored")
    func removedFunction() {
        let comparison = compare(recorded: [f(cyclomatic: 20, cognitive: 5)], current: [])
        #expect(counts(comparison) == [0, 0, 0])
    }

    @Test("A resolved violation is ignored")
    func resolvedViolation() {
        let comparison = compare(
            recorded: [f(cyclomatic: 20, cognitive: 5)], current: [f(cyclomatic: 10, cognitive: 5)])
        #expect(counts(comparison) == [0, 0, 0])
    }

    @Test("Only the metric that rose is reported")
    func oneMetricWorsened() {
        let comparison = compare(
            recorded: [f(cyclomatic: 20, cognitive: 16)],
            current: [f(cyclomatic: 20, cognitive: 19)])
        #expect(counts(comparison) == [0, 1, 0])
        #expect(
            comparison.regressions.first?.changes == [.cognitive: Change.worsened(previous: 16)])
    }

    @Test("A rise in a metric that stays below the threshold is ignored")
    func otherMetricRisesBelowThreshold() {
        let comparison = compare(
            recorded: [f(cyclomatic: 20, cognitive: 3)], current: [f(cyclomatic: 20, cognitive: 9)])
        #expect(counts(comparison) == [0, 0, 1])
    }

    @Test("A function with a new and a worsened metric counts as new")
    func newAndWorsenedTogether() {
        let comparison = compare(
            recorded: [f(cyclomatic: 18, cognitive: 8)],
            current: [f(cyclomatic: 20, cognitive: 16)])
        #expect(counts(comparison) == [1, 0, 0])
        #expect(
            comparison.regressions.first?.changes == [
                .cyclomatic: Change.worsened(previous: 18), .cognitive: Change.new(previous: 8),
            ])
    }

    @Test("A renamed function is new")
    func renamed() {
        let comparison = compare(
            recorded: [f(signature: "func a()", cyclomatic: 20, cognitive: 5)],
            current: [f(signature: "func b()", cyclomatic: 20, cognitive: 5)])
        #expect(counts(comparison) == [1, 0, 0])
    }

    @Test("The same signature in another type is new")
    func differentType() {
        let comparison = compare(
            recorded: [f(type: "T", cyclomatic: 20, cognitive: 5)],
            current: [f(type: "U", cyclomatic: 20, cognitive: 5)])
        #expect(counts(comparison) == [1, 0, 0])
    }

    @Test("Free functions are matched by signature alone")
    func freeFunctions() {
        let comparison = compare(
            recorded: [f(type: nil, cyclomatic: 20, cognitive: 5)],
            current: [f(type: nil, cyclomatic: 21, cognitive: 5)])
        #expect(counts(comparison) == [0, 1, 0])
    }

    @Test(
        "Values at the threshold boundary",
        arguments: [
            (15, 15, [0, 0, 1]),
            (14, 15, [1, 0, 0]),
            (15, 16, [0, 1, 0]),
            (14, 14, [0, 0, 0]),
        ])
    func boundary(recorded: Int, current: Int, expected: [Int]) {
        let comparison = compare(
            recorded: [f(cyclomatic: recorded, cognitive: 0)],
            current: [f(cyclomatic: current, cognitive: 0)])
        #expect(counts(comparison) == expected)
    }

    @Test("Boundary changes carry the recorded value")
    func boundaryPreviousValues() {
        let crossed = compare(
            recorded: [f(cyclomatic: 14, cognitive: 0)], current: [f(cyclomatic: 15, cognitive: 0)])
        #expect(crossed.regressions.first?.changes == [.cyclomatic: Change.new(previous: 14)])
        let worsened = compare(
            recorded: [f(cyclomatic: 15, cognitive: 0)], current: [f(cyclomatic: 16, cognitive: 0)])
        #expect(worsened.regressions.first?.changes == [.cyclomatic: Change.worsened(previous: 15)])
    }

    @Test("A per-type rule decides the threshold")
    func perTypeThreshold() {
        let configuration = ThresholdConfiguration(
            defaultThreshold: 15,
            rules: [ThresholdRule(suffix: "ViewModel", threshold: 10)])
        let comparison = compare(
            recorded: [file("/r/A.swift", f(type: "XViewModel", cyclomatic: 9, cognitive: 0))],
            current: [file("/r/A.swift", f(type: "XViewModel", cyclomatic: 11, cognitive: 0))],
            threshold: nil, configuration: configuration)
        #expect(counts(comparison) == [1, 0, 0])
        #expect(comparison.regressions.first?.changes == [.cyclomatic: Change.new(previous: 9)])
    }

    @Test("The current threshold is applied to the recorded value")
    func currentThresholdAppliesToRecordedValue() {
        let comparison = compare(
            recorded: [f(cyclomatic: 12, cognitive: 0)], current: [f(cyclomatic: 13, cognitive: 0)],
            threshold: 10)
        #expect(counts(comparison) == [0, 1, 0])
    }

    @Test("A metric outside the gated set is ignored")
    func cognitiveOnly() {
        let comparison = compare(
            recorded: [file("/r/A.swift", f(cyclomatic: 18, cognitive: 5))],
            current: [file("/r/A.swift", f(cyclomatic: 30, cognitive: 5))],
            metrics: [.cognitive])
        #expect(counts(comparison) == [0, 0, 0])
    }

    @Test("A suppressed metric is ignored")
    func suppressedMetric() {
        let comparison = compare(
            recorded: [f(cyclomatic: 18, cognitive: 5)],
            current: [f(cyclomatic: 30, cognitive: 5, suppressed: [.cyclomatic])])
        #expect(counts(comparison) == [0, 0, 0])
    }

    @Test("A function without a threshold is ignored")
    func noThreshold() {
        let configuration = ThresholdConfiguration(
            rules: [ThresholdRule(suffix: "ViewModel", threshold: 10)])
        let comparison = compare(
            recorded: [file("/r/A.swift", f(cyclomatic: 18, cognitive: 5))],
            current: [file("/r/A.swift", f(cyclomatic: 30, cognitive: 5))],
            threshold: nil, configuration: configuration)
        #expect(counts(comparison) == [0, 0, 0])
    }

    @Test("A baseline that holds only violations still works")
    func violationsOnlyBaseline() {
        let comparison = compare(
            recorded: [f(signature: "func old()", cyclomatic: 20, cognitive: 0)],
            current: [
                f(signature: "func old()", cyclomatic: 20, cognitive: 0, line: 1),
                f(signature: "func grown()", cyclomatic: 16, cognitive: 0, line: 9),
            ])
        #expect(counts(comparison) == [1, 0, 1])
        #expect(comparison.regressions.first?.changes == [.cyclomatic: Change.new(previous: nil)])
    }
}

@Suite("Baseline comparison of indistinguishable functions", .tags(.unit))
struct BaselineAmbiguousFunctionTests {

    private func functions(_ values: [(Int, Int)]) -> [FunctionComplexity] {
        values.enumerated().map { index, value in
            f(cyclomatic: value.0, cognitive: value.1, line: index + 1)
        }
    }

    private func compareValues(
        recorded: [(Int, Int)], current: [(Int, Int)]
    ) -> BaselineComparison {
        compare(recorded: functions(recorded), current: functions(current))
    }

    @Test("Unchanged duplicates are tolerated")
    func unchanged() {
        let comparison = compareValues(recorded: [(20, 0), (5, 0)], current: [(20, 0), (5, 0)])
        #expect(counts(comparison) == [0, 0, 1])
    }

    @Test("The order of duplicates does not matter")
    func reordered() {
        let comparison = compareValues(recorded: [(20, 0), (5, 0)], current: [(5, 0), (20, 0)])
        #expect(counts(comparison) == [0, 0, 1])
    }

    @Test("The second highest is compared with the second highest")
    func secondRankCrossesThreshold() {
        let comparison = compareValues(recorded: [(20, 0), (5, 0)], current: [(20, 0), (16, 0)])
        #expect(counts(comparison) == [1, 0, 1])
        #expect(comparison.regressions.first?.changes == [.cyclomatic: Change.new(previous: 5)])
    }

    @Test("The highest is compared with the highest")
    func firstRankWorsens() {
        let comparison = compareValues(recorded: [(20, 0), (18, 0)], current: [(22, 0), (18, 0)])
        #expect(counts(comparison) == [0, 1, 1])
        #expect(
            comparison.regressions.first?.changes == [.cyclomatic: Change.worsened(previous: 20)])
    }

    @Test("A duplicate beyond the recorded count is new")
    func moreCurrentThanRecorded() {
        let comparison = compareValues(recorded: [(20, 0)], current: [(20, 0), (16, 0)])
        #expect(counts(comparison) == [1, 0, 1])
        #expect(comparison.regressions.first?.changes == [.cyclomatic: Change.new(previous: nil)])
        #expect(comparison.regressions.first?.function.location.line == 2)
    }

    @Test("Fewer duplicates than recorded are compared from the top")
    func fewerCurrentThanRecorded() {
        let comparison = compareValues(recorded: [(20, 0), (18, 0)], current: [(18, 0)])
        #expect(counts(comparison) == [0, 0, 1])
    }

    // Known limit of comparing rank by rank: (20, 16) is worse than either
    // recorded function in one metric, yet each metric on its own did not rise.
    @Test("Values swapped between duplicates are not detected")
    func swappedValuesAreTolerated() {
        let comparison = compareValues(recorded: [(20, 3), (5, 16)], current: [(20, 16), (5, 3)])
        #expect(counts(comparison) == [0, 0, 1])
    }
}

@Suite("Baseline comparison across files", .tags(.unit))
struct BaselineMoveTests {

    private let moved = f(cyclomatic: 20, cognitive: 5)

    @Test("A function moved to another file with the same values is tolerated")
    func movedUnchanged() {
        let comparison = compare(
            recorded: [file("/r/A.swift", moved), file("/r/B.swift")],
            current: [file("/r/A.swift"), file("/r/B.swift", moved)])
        #expect(counts(comparison) == [0, 0, 1])
    }

    @Test("A function that moved and rose is worsened")
    func movedAndWorsened() {
        let comparison = compare(
            recorded: [file("/r/A.swift", moved)],
            current: [file("/r/B.swift", f(cyclomatic: 25, cognitive: 5))])
        #expect(counts(comparison) == [0, 1, 0])
        #expect(
            comparison.regressions.first?.changes == [.cyclomatic: Change.worsened(previous: 20)])
        #expect(comparison.regressions.first?.filePath == "/r/B.swift")
    }

    @Test("Two recorded candidates make the moved function new")
    func twoRecordedCandidates() {
        let comparison = compare(
            recorded: [file("/r/A.swift", moved), file("/r/C.swift", moved)],
            current: [file("/r/B.swift", moved)])
        #expect(counts(comparison) == [1, 0, 0])
    }

    @Test("Two current candidates make both new")
    func twoCurrentCandidates() {
        let comparison = compare(
            recorded: [file("/r/A.swift", moved)],
            current: [file("/r/B.swift", moved), file("/r/C.swift", moved)])
        #expect(counts(comparison) == [2, 0, 0])
    }

    @Test("A copy is new while the original stays tolerated")
    func copiedFunction() {
        let comparison = compare(
            recorded: [file("/r/A.swift", moved)],
            current: [file("/r/A.swift", moved), file("/r/B.swift", moved)])
        #expect(counts(comparison) == [1, 0, 1])
        #expect(comparison.regressions.map(\.filePath) == ["/r/B.swift"])
    }

    @Test("Functions of a renamed file are followed")
    func renamedFile() {
        let comparison = compare(
            recorded: [file("/r/Old.swift", moved)], current: [file("/r/New.swift", moved)])
        #expect(counts(comparison) == [0, 0, 1])
        #expect(comparison.matchedFileCount == 0)
    }

    @Test("A function that moved and was renamed is new")
    func movedAndRenamed() {
        let comparison = compare(
            recorded: [file("/r/A.swift", f(signature: "func a()", cyclomatic: 20, cognitive: 5))],
            current: [file("/r/B.swift", f(signature: "func b()", cyclomatic: 20, cognitive: 5))])
        #expect(counts(comparison) == [1, 0, 0])
    }

    @Test("A free function is followed to another file")
    func movedFreeFunction() {
        let free = f(type: nil, cyclomatic: 20, cognitive: 5)
        let comparison = compare(
            recorded: [file("/r/A.swift", free)], current: [file("/r/B.swift", free)])
        #expect(counts(comparison) == [0, 0, 1])
    }

    @Test("Duplicates inside a file are never followed to another file")
    func duplicatesAreNotFollowed() {
        let first = f(cyclomatic: 20, cognitive: 5, line: 1)
        let second = f(cyclomatic: 18, cognitive: 5, line: 9)
        let comparison = compare(
            recorded: [file("/r/A.swift", moved)],
            current: [file("/r/B.swift", first, second)])
        #expect(counts(comparison) == [2, 0, 0])
    }

    @Test("Recorded duplicates are not candidates, so a single other candidate is followed")
    func recordedDuplicatesAreNotCandidates() {
        let comparison = compare(
            recorded: [
                file(
                    "/r/A.swift",
                    f(cyclomatic: 30, cognitive: 5, line: 1),
                    f(cyclomatic: 30, cognitive: 5, line: 9)),
                file("/r/C.swift", f(cyclomatic: 18, cognitive: 5)),
            ],
            current: [file("/r/B.swift", f(cyclomatic: 19, cognitive: 5))])
        #expect(counts(comparison) == [0, 1, 0])
        #expect(
            comparison.regressions.first?.changes == [.cyclomatic: Change.worsened(previous: 18)])
    }
}

@Suite("Baseline comparison summary", .tags(.unit))
struct BaselineSummaryTests {

    private func mixedComparison(baselineVersion: String? = nil) -> BaselineComparison {
        let recorded = [
            file(
                "/b/S/A.swift",
                f(signature: "func w()", cyclomatic: 18, cognitive: 0),
                f(signature: "func t1()", cyclomatic: 20, cognitive: 0),
                f(signature: "func t2()", cyclomatic: 20, cognitive: 0)),
            file("/b/S/B.swift", f(signature: "func t3()", cyclomatic: 20, cognitive: 0)),
        ]
        let current = [
            file(
                "/h/S/A.swift",
                f(signature: "func w()", cyclomatic: 23, cognitive: 0, line: 1),
                f(signature: "func t1()", cyclomatic: 20, cognitive: 0, line: 2),
                f(signature: "func t2()", cyclomatic: 19, cognitive: 0, line: 3),
                f(signature: "func n1()", cyclomatic: 16, cognitive: 0, line: 4)),
            file("/h/S/B.swift", f(signature: "func t3()", cyclomatic: 20, cognitive: 0)),
            file("/h/S/C.swift", f(signature: "func n2()", cyclomatic: 0, cognitive: 16)),
        ]
        return compare(recorded: recorded, current: current, baselineVersion: baselineVersion)
    }

    @Test("Counts add up per function")
    func countsPerFunction() {
        let comparison = mixedComparison()
        #expect(counts(comparison) == [2, 1, 3])
        #expect(comparison.regressions.count == 3)
        #expect(
            comparison.regressions.map(\.function.signature) == [
                "func w()", "func n1()", "func n2()",
            ])
    }

    @Test("changes(for:in:) returns the changes of a regression and nothing for other functions")
    func changesLookup() {
        let comparison = mixedComparison()
        let worsened = f(signature: "func w()", cyclomatic: 23, cognitive: 0, line: 1)
        let tolerated = f(signature: "func t1()", cyclomatic: 20, cognitive: 0, line: 2)

        #expect(
            comparison.changes(for: worsened, in: "/h/S/A.swift")
                == [.cyclomatic: Change.worsened(previous: 18)])
        #expect(comparison.changes(for: tolerated, in: "/h/S/A.swift").isEmpty)
    }

    @Test("changes(for:in:) tells apart functions at the same position in different files")
    func changesLookupAcrossFiles() {
        let same = f(cyclomatic: 20, cognitive: 0)
        let comparison = compare(
            recorded: [file("/r/A.swift", same)],
            current: [file("/r/A.swift", same), file("/r/B.swift", same)])

        #expect(comparison.changes(for: same, in: "/r/A.swift").isEmpty)
        #expect(
            comparison.changes(for: same, in: "/r/B.swift") == [
                .cyclomatic: Change.new(previous: nil)
            ])
    }

    @Test("Matched and analyzed file counts")
    func fileCounts() {
        let comparison = mixedComparison()
        #expect(comparison.matchedFileCount == 2)
        #expect(comparison.currentFileCount == 3)
        #expect(comparison.baselineFileCount == 2)
    }

    @Test("Summary line")
    func summaryLine() {
        #expect(
            mixedComparison().summary
                == "baseline: 2 new, 1 worsened, 3 unchanged or improved (2 of 3 files matched)")
    }

    @Test("No version warning when the versions are equal")
    func sameVersion() {
        #expect(
            mixedComparison(baselineVersion: "1.9.0").versionWarning(currentVersion: "1.9.0") == nil
        )
    }

    @Test("Version warning names both versions")
    func differentVersion() throws {
        let warning = try #require(
            mixedComparison(baselineVersion: "1.9.0").versionWarning(currentVersion: "1.10.0"))
        #expect(
            warning.hasPrefix(
                "Warning: baseline was created by swift-complexity 1.9.0 (this is 1.10.0)."))
        #expect(warning.contains("recreate the baseline"))
    }

    @Test("Version warning for a baseline without a version")
    func missingVersion() throws {
        let warning = try #require(mixedComparison().versionWarning(currentVersion: "1.9.0"))
        #expect(warning.contains("swift-complexity 1.8.0 or earlier (this is 1.9.0)"))
    }

    @Test("Unmatched files warning only when both sides have files and none match")
    func unmatchedFilesWarning() {
        let function = f(cyclomatic: 20, cognitive: 0)
        let unrelated = compare(
            recorded: [file("/b/X.swift", function)], current: [file("/h/Y.swift", function)])
        #expect(
            unrelated.unmatchedFilesWarning
                == "Warning: no file in the baseline matches the analyzed files. "
                + "Every violation is reported as new.")
        #expect(mixedComparison().unmatchedFilesWarning == nil)
        #expect(
            compare(recorded: [], current: [file("/h/Y.swift", function)]).unmatchedFilesWarning
                == nil)
        #expect(
            compare(recorded: [file("/b/X.swift", function)], current: []).unmatchedFilesWarning
                == nil)
    }
}

@Suite("Baseline comparison at scale", .tags(.unit))
struct BaselineScaleTests {

    @Test("A baseline with 100,000 functions is compared")
    func largeBaseline() {
        let functions = (0..<100_000).map { index in
            f(signature: "func f\(index)()", cyclomatic: 20, cognitive: 0, line: index + 1)
        }
        let recorded = stride(from: 0, to: functions.count, by: 100).map { start in
            ComplexityResult(
                filePath: "/b/S/F\(start).swift", functions: Array(functions[start..<start + 100]))
        }
        let current = recorded.map {
            ComplexityResult(
                filePath: $0.filePath.replacingOccurrences(of: "/b/", with: "/h/"),
                functions: $0.functions)
        }

        let comparison = BaselineComparator.compare(
            current: current, baseline: BaselineFile(toolVersion: nil, results: recorded),
            fallbackThreshold: 15)

        #expect(comparison.toleratedCount == 100_000)
        #expect(comparison.regressions.isEmpty)
        #expect(comparison.matchedFileCount == 1_000)
    }
}
