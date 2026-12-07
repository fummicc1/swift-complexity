import Foundation

#if canImport(FoundationXML)
    import FoundationXML
#endif
import SwiftParser
import SwiftSyntax
import Testing

@testable import SwiftComplexityCore

private func analyze(_ source: String, recordsContributions: Bool = true) async throws
    -> ComplexityResult
{
    try await ComplexityAnalyzer(recordsContributions: recordsContributions).analyze(
        sourceFile: Parser.parse(source: source), filePath: "test.swift")
}

private func breakdown(of source: String, function: String = "f") async throws
    -> ComplexityBreakdown
{
    let result = try await analyze(source)
    let match = try #require(result.functions.first { $0.name == function })
    return try #require(match.contributions)
}

/// "line:column construct +points", with " nN" for the nesting part when present.
private func entries(_ contributions: [ComplexityContribution]) -> [String] {
    contributions.map {
        "\($0.location.line):\($0.location.column) \($0.construct.rawValue) +\($0.points)"
            + ($0.nesting.map { " n\($0)" } ?? "")
    }
}

@Suite("Contribution positions", .tags(.unit, .calculators))
struct ContributionPositionTests {
    @Test("if, else if and else point at their own keywords")
    func ifChain() async throws {
        // Line 3 is "    else if": `else` starts at column 5, `if` at column 10.
        let breakdown = try await breakdown(
            of: """
                func f(a: Int) {
                    if a > 0 { print(1) }
                    else if a < 0 { print(2) }
                    else { print(3) }
                }
                """)
        #expect(
            entries(breakdown.cognitive) == [
                "2:5 if +1 n0", "3:10 else if +1 n0", "4:5 else +1 n0",
            ])
        #expect(entries(breakdown.cyclomatic) == ["2:5 if +1", "3:10 else if +1"])
    }

    @Test("guard and while count their conditions in cyclomatic only")
    func guardAndWhile() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(a: Int) {
                    guard a > 0, a < 9 else { return }
                    while a > 1, a < 8 { break }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:5 guard +1 n0", "3:5 while +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["2:5 guard +2", "3:5 while +2"])
    }

    @Test("A for loop's where clause is a cyclomatic entry at the where keyword")
    func forWhere() async throws {
        // "    for x in xs where": `where` starts at column 17.
        let breakdown = try await breakdown(
            of: """
                func f(xs: [Int]) {
                    for x in xs where x > 0 { print(x) }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:5 for +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["2:5 for +1", "2:17 where +1"])
    }

    @Test("repeat points at the repeat keyword")
    func repeatLoop() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(a: Int) {
                    repeat { print(a) } while a > 0
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:5 repeat +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["2:5 repeat +1"])
    }

    @Test("switch is one cognitive entry; each case label is a cyclomatic entry")
    func switchCases() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(a: Int) {
                    switch a {
                    case 1: print(1)
                    case 2, 3: print(2)
                    default: print(0)
                    }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:5 switch +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["3:5 case +1", "4:5 case +1"])
    }

    @Test("catch points at the catch keyword")
    func catchClause() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(g: () throws -> Void) {
                    do { try g() }
                    catch { print(error) }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["3:5 catch +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["3:5 catch +1"])
    }

    @Test("A ternary points at its question mark")
    func ternary() async throws {
        // "    return a > 0 ?": `?` is at column 18.
        let breakdown = try await breakdown(
            of: """
                func f(a: Int) -> Int {
                    return a > 0 ? 1 : 2
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:18 ?: +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["2:18 ?: +1"])
    }

    @Test("Logical operators point at the operator; cognitive skips the first of a sequence")
    func logicalOperators() async throws {
        // "    return a && b && c": the operators are at columns 14 and 19.
        let breakdown = try await breakdown(
            of: """
                func f(a: Bool, b: Bool, c: Bool) -> Bool {
                    return a && b && c
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:19 && +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["2:14 && +1", "2:19 && +1"])
    }

    @Test("Logical operators inside an if condition are not cognitive entries")
    func logicalOperatorsInCondition() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(a: Bool, b: Bool, c: Bool) {
                    if a && b && c { print(a) }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:5 if +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["2:5 if +1", "2:10 && +1", "2:15 && +1"])
    }

    @Test("?? is a cyclomatic entry only")
    func nilCoalescing() async throws {
        // "    return a ?? b": `??` is at column 14.
        let breakdown = try await breakdown(
            of: """
                func f(a: Int?, b: Int) -> Int {
                    return a ?? b
                }
                """)
        #expect(entries(breakdown.cognitive).isEmpty)
        #expect(entries(breakdown.cyclomatic) == ["2:14 ?? +1"])
    }

    @Test("An if with three conditions is one entry worth three cyclomatic points")
    func multipleConditions() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(a: Int) {
                    if a > 0, a < 9, a != 5 { print(a) }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:5 if +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["2:5 if +3"])
    }

    @Test("Columns count UTF-8 bytes, like function locations")
    func columnsAreUTF8Offsets() async throws {
        // `let s = "` takes columns 5-13, the three kanji take 9 bytes (14-22),
        // then `"; ` takes 23-25, so `if` starts at column 26. Counting
        // characters instead would give 20.
        let breakdown = try await breakdown(
            of: """
                func f(a: Int) {
                    let s = "日本語"; if a > 0 { print(s) }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:26 if +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["2:26 if +1"])
    }

    @Test("Entries on one line are ordered by column")
    func sameLineOrder() async throws {
        // "    if a > 0 { print(a > 1 ?": `?` is at column 28.
        let breakdown = try await breakdown(
            of: """
                func f(a: Int) {
                    if a > 0 { print(a > 1 ? 1 : 2) }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["2:5 if +1 n0", "2:28 ?: +2 n1"])
        #expect(entries(breakdown.cyclomatic) == ["2:5 if +1", "2:28 ?: +1"])
    }

    @Test("A declaration without a body has its base values and two empty lists")
    func noBody() async throws {
        // Protocol requirements are not reported at all, so a body-less
        // declaration in a class stands in for one.
        let result = try await analyze("class C { func f() }")
        let function = try #require(result.functions.first { $0.name == "f" })
        #expect(function.cyclomaticComplexity == 1)
        #expect(function.cognitiveComplexity == 0)
        #expect(function.contributions == ComplexityBreakdown(cyclomatic: [], cognitive: []))
    }

    @Test("A closure's constructs belong to the enclosing function")
    func closure() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(xs: [Int]) {
                    xs.forEach { x in
                        if x > 0 { print(x) }
                    }
                }
                """)
        #expect(entries(breakdown.cognitive) == ["3:9 if +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["3:9 if +1"])
    }
}

@Suite("Contribution logical sequences", .tags(.unit, .calculators))
struct ContributionLogicalSequenceTests {
    private func cognitive(_ expression: String) async throws -> [String] {
        let breakdown = try await breakdown(
            of: """
                func f(a: Bool, b: Bool, c: Bool, d: Bool, g: (Bool) -> Bool) -> Bool {
                    return \(expression)
                }
                """)
        return entries(breakdown.cognitive)
    }

    @Test("A single operator is free")
    func single() async throws {
        #expect(try await cognitive("a && b").isEmpty)
    }

    @Test("Mixing && and || continues the sequence")
    func mixed() async throws {
        // "    return a && b ||": `||` is at column 19.
        #expect(try await cognitive("a && b || c") == ["2:19 || +1 n0"])
    }

    @Test("A comparison between two operators restarts the sequence")
    func comparisonRestarts() async throws {
        #expect(try await cognitive("a && b == c && d").isEmpty)
    }

    @Test("A call's arguments form their own sequence")
    func callArguments() async throws {
        #expect(try await cognitive("g(a && b) && c").isEmpty)
        // "    return c && g(a && b &&": the scored operator is at column 26.
        #expect(try await cognitive("c && g(a && b && d)") == ["2:26 && +1 n0"])
    }
}

@Suite("Contribution #if handling", .tags(.unit, .calculators))
struct ContributionIfConfigTests {
    @Test("With equal clauses, the first one is kept")
    func tie() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(x: Int) {
                    #if DEBUG
                        if x > 1 { print(x) }
                    #else
                        while x > 2 { break }
                    #endif
                }
                """)
        #expect(entries(breakdown.cognitive) == ["3:9 if +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["3:9 if +1"])
    }

    @Test("A nested #if contributes its largest clause to the outer clause")
    func nested() async throws {
        // Line 6 is "            if x > 2 { if": the two ifs are at columns 13 and 24.
        let breakdown = try await breakdown(
            of: """
                func f(x: Int) {
                    #if A
                        #if B
                            if x > 1 { print(x) }
                        #else
                            if x > 2 { if x > 3 { print(x) } }
                        #endif
                    #else
                        if x > 4 { print(x) }
                    #endif
                }
                """)
        #expect(entries(breakdown.cognitive) == ["6:13 if +1 n0", "6:24 if +2 n1"])
        #expect(entries(breakdown.cyclomatic) == ["6:13 if +1", "6:24 if +1"])
    }

    @Test("An empty clause is skipped")
    func emptyClause() async throws {
        let breakdown = try await breakdown(
            of: """
                func f(x: Int) {
                    #if A
                    #else
                        if x > 1 { print(x) }
                    #endif
                }
                """)
        #expect(entries(breakdown.cognitive) == ["4:9 if +1 n0"])
        #expect(entries(breakdown.cyclomatic) == ["4:9 if +1"])
    }

    @Test("else if chains and logical sequences keep their values inside and after #if")
    func elseIfAndSequence() async throws {
        let source = """
            func f(x: Int, a: Bool, b: Bool, c: Bool) -> Bool {
                #if A
                    if x > 1 { print(x) } else if x > 2 { print(x) } else { print(0) }
                #endif
                return a && b && c
            }
            """
        let plain = try #require(try await analyze(source, recordsContributions: false).functions.first)
        let explained = try #require(try await analyze(source).functions.first)
        #expect(plain.cognitiveComplexity == 4)
        #expect(plain.cyclomaticComplexity == 5)
        #expect(explained.cognitiveComplexity == 4)
        #expect(explained.cyclomaticComplexity == 5)
        #expect(
            entries(try #require(explained.contributions).cognitive) == [
                "3:9 if +1 n0", "3:36 else if +1 n0", "3:58 else +1 n0", "5:19 && +1 n0",
            ])
    }
}

@Suite("Contribution invariants", .tags(.unit, .calculators))
struct ContributionInvariantTests {
    @Test("In every fixture, cognitive points are 1 + nesting and entries are in source order")
    func pointsAndOrder() async throws {
        let fixtures = try #require(
            Bundle.module.urls(forResourcesWithExtension: "swift", subdirectory: "Fixtures"))
        #expect(!fixtures.isEmpty)

        for url in fixtures {
            let source = try String(contentsOf: url, encoding: .utf8)
            let result = try await analyze(source)
            for function in result.functions {
                let label = "\(url.lastPathComponent) \(function.name)"
                let breakdown = try #require(function.contributions, "\(label)")
                for entry in breakdown.cognitive {
                    #expect(entry.points == 1 + (entry.nesting ?? -1), "\(label)")
                }
                for entry in breakdown.cyclomatic {
                    #expect(entry.nesting == nil, "\(label)")
                    #expect(entry.points >= 1, "\(label)")
                }
                for list in [breakdown.cognitive, breakdown.cyclomatic] {
                    let positions = list.map { [$0.location.line, $0.location.column] }
                    #expect(
                        positions == positions.sorted { $0.lexicographicallyPrecedes($1) },
                        "\(label)")
                }
            }
        }
    }
}

@Suite("Contribution output", .tags(.unit, .formatters))
struct ContributionOutputTests {
    private let source = """
        struct Parser {
            func f(xs: [Int]) -> Bool {
                for x in xs {
                    if x > 0 && x < 9 { return true }
                }
                return false
            }
        }
        """

    @Test("JSON groups entries by metric; only cognitive entries carry nesting")
    func jsonShape() async throws {
        let result = try await analyze(source)
        let json = OutputFormatter().format(
            results: [result], format: .json, options: OutputOptions())
        let root = try #require(
            try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let files = try #require(root["files"] as? [[String: Any]])
        let functions = try #require(files.first?["functions"] as? [[String: Any]])
        let contributions = try #require(functions.first?["contributions"] as? [String: Any])
        #expect(Set(contributions.keys) == ["cyclomatic", "cognitive"])

        let cognitive = try #require(contributions["cognitive"] as? [[String: Any]])
        let cyclomatic = try #require(contributions["cyclomatic"] as? [[String: Any]])
        #expect(cognitive.count == 2)
        #expect(cyclomatic.count == 3)
        for entry in cognitive {
            #expect(Set(entry.keys) == ["location", "construct", "points", "nesting"])
        }
        for entry in cyclomatic {
            #expect(Set(entry.keys) == ["location", "construct", "points"])
        }
        #expect(cyclomatic.map { $0["construct"] as? String } == ["for", "if", "&&"])
        let location = try #require(cognitive.last?["location"] as? [String: Int])
        #expect(location == ["line": 4, "column": 13])
    }

    @Test("Recorded results survive a JSON round trip, and old JSON still decodes")
    func jsonRoundTrip() async throws {
        let explained = try #require(try await analyze(source).functions.first)
        let decoded = try JSONDecoder().decode(
            FunctionComplexity.self, from: JSONEncoder().encode(explained))
        #expect(decoded == explained)

        let plain = try #require(
            try await analyze(source, recordsContributions: false).functions.first)
        let plainData = try JSONEncoder().encode(plain)
        #expect(!String(decoding: plainData, as: UTF8.self).contains("contributions"))
        let decodedPlain = try JSONDecoder().decode(FunctionComplexity.self, from: plainData)
        #expect(decodedPlain.contributions == nil)
        #expect(decodedPlain == plain)
    }

    @Test("--cyclomatic-only limits the text breakdown to cyclomatic")
    func textCyclomaticOnly() async throws {
        let result = try await analyze(source)
        let text = OutputFormatter().format(
            results: [result], format: .text, options: OutputOptions(showCyclomaticOnly: true))
        #expect(text.contains("  cyclomatic 4, 1 is the base value\n"))
        #expect(text.contains("    4:22     &&      +1"))
        #expect(!text.contains("cognitive 3"))
        #expect(!text.contains("from nesting"))
    }

    @Test("A per-type threshold decides which metric is marked as reached")
    func perTypeThreshold() async throws {
        let result = try await analyze(source)
        let configuration = ThresholdConfiguration(
            rules: [ThresholdRule(suffix: "Parser", threshold: 4)])
        let text = OutputFormatter().format(
            results: [result], format: .text,
            options: OutputOptions(threshold: 2, thresholdConfiguration: configuration))
        #expect(text.contains("  cognitive 3, 1 from nesting\n"))
        #expect(text.contains("  cyclomatic 4, 1 is the base value (threshold 4 reached)"))
    }

    @Test("XML groups entries by metric and escapes operators")
    func xmlShape() async throws {
        let result = try await analyze(source)
        let xml = OutputFormatter().format(
            results: [result], format: .xml, options: OutputOptions())
        #expect(
            xml.contains(
                """
                      <contributions>
                        <cyclomatic>
                          <contribution construct="for" line="3" column="9" points="1"/>
                          <contribution construct="if" line="4" column="13" points="1"/>
                          <contribution construct="&amp;&amp;" line="4" column="22" points="1"/>
                        </cyclomatic>
                        <cognitive>
                          <contribution construct="for" line="3" column="9" points="1" nesting="0"/>
                          <contribution construct="if" line="4" column="13" points="2" nesting="1"/>
                        </cognitive>
                      </contributions>

                """))
        #expect(!xml.contains("metric="))

        let parser = XMLParser(data: Data(xml.utf8))
        #expect(parser.parse(), "\(String(describing: parser.parserError))")
    }

    @Test("A function without entries still has both XML groups")
    func xmlEmptyGroups() async throws {
        let result = try await analyze("func f() {}")
        let xml = OutputFormatter().format(
            results: [result], format: .xml, options: OutputOptions())
        #expect(xml.contains("        <cyclomatic>\n        </cyclomatic>\n"))
        #expect(xml.contains("        <cognitive>\n        </cognitive>\n"))
        #expect(XMLParser(data: Data(xml.utf8)).parse())
    }

    @Test("Construct raw values are the strings the output carries")
    func constructRawValues() {
        #expect(
            ComplexityConstruct.allCases.map(\.rawValue) == [
                "if", "else if", "else", "guard", "for", "where", "while", "repeat", "switch",
                "case", "catch", "?:", "&&", "||", "??",
            ])
    }

    @Test("xcode and sarif output ignore recorded contributions")
    func otherFormatsUnchanged() async throws {
        let plain = try await analyze(source, recordsContributions: false)
        let explained = try await analyze(source)
        let options = OutputOptions(threshold: 2)
        for format in [OutputFormat.xcode, .sarif] {
            #expect(
                OutputFormatter().format(results: [plain], format: format, options: options)
                    == OutputFormatter().format(
                        results: [explained], format: format, options: options))
        }
    }
}
