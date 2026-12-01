import Foundation

let usage = """
    Usage:
      swift crap-report.swift <complexity.json> --xccov <xccov.json> [--threshold <score>]
      swift crap-report.swift <complexity.json> --llvm-cov <llvm-cov.json> [--threshold <score>]

    complexity.json  swift-complexity 1.7.0 or later: `swift-complexity Sources --recursive --format json`
    xccov.json       `xcrun xccov view --report --json <result>.xcresult`
    llvm-cov.json    the file `swift test --enable-code-coverage --show-codecov-path` points at

    Prints a Markdown table, worst score first. With --threshold, exits 1 when a score is above it.
    """

struct ComplexityReport: Decodable {
    let files: [File]

    struct File: Decodable {
        let filePath: String
        let functions: [Function]
    }

    struct Function: Decodable {
        let name: String
        let cyclomaticComplexity: Int
        let location: Position
        let endLocation: Position?
    }

    struct Position: Decodable {
        let line: Int
        let column: Int
    }
}

struct XccovReport: Decodable {
    let targets: [Target]

    struct Target: Decodable {
        let files: [File]
    }

    struct File: Decodable {
        let path: String
        let functions: [Function]
    }

    struct Function: Decodable {
        let name: String
        let lineNumber: Int
        let coveredLines: Int
        let executableLines: Int
    }
}

struct LLVMCovReport: Decodable {
    let data: [Export]

    struct Export: Decodable {
        let functions: [Function]
    }

    struct Function: Decodable {
        let filenames: [String]
        let regions: [[Int]]
    }
}

struct Region {
    let start: (line: Int, column: Int)
    let end: (line: Int, column: Int)
    let count: Int
    let kind: Int

    init?(_ raw: [Int]) {
        guard raw.count >= 8 else { return nil }
        start = (raw[0], raw[1])
        end = (raw[2], raw[3])
        count = raw[4]
        kind = raw[7]
    }
}

struct LineCoverage {
    var covered: Int
    var executable: Int

    var ratio: Double { Double(covered) / Double(executable) }
}

struct Row {
    let file: String
    let line: Int
    let name: String
    let complexity: Int
    let coverage: Double

    var crap: Double {
        let cc = Double(complexity)
        return cc * cc * pow(1 - coverage, 3) + cc
    }
}

struct ReportError: Error, CustomStringConvertible {
    let description: String
}

func canonicalPath(_ path: String) -> String {
    URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
}

func displayPath(_ path: String) -> String {
    let root = canonicalPath(FileManager.default.currentDirectoryPath) + "/"
    let full = canonicalPath(path)
    return full.hasPrefix(root) ? String(full.dropFirst(root.count)) : path
}

func decode<T: Decodable>(_ type: T.Type, from path: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(contentsOf: URL(fileURLWithPath: path)))
}

typealias CoverageLookup = (_ file: String, _ functions: [ComplexityReport.Function]) throws
    -> [LineCoverage?]

func span(of function: ComplexityReport.Function) throws -> (start: (Int, Int), end: (Int, Int)) {
    guard let end = function.endLocation else {
        throw ReportError(
            description:
                "'\(function.name)' has no endLocation; use swift-complexity 1.7.0 or later.")
    }
    return ((function.location.line, function.location.column), (end.line, end.column))
}

// xccov gives the line of a function's opening brace, so a multi-line signature never matches
// the declaration line; the line range is what identifies the function.
func xccovLookup(_ report: XccovReport) -> CoverageLookup {
    let synthesized = [
        "closure #", "implicit closure", "variable initialization", "default argument",
        "property wrapper backing initializer",
    ]
    var byFile: [String: [Int: XccovReport.Function]] = [:]
    for file in report.targets.flatMap(\.files) {
        let path = canonicalPath(file.path)
        for function in file.functions
        where !synthesized.contains(where: function.name.hasPrefix) {
            byFile[path, default: [:]][function.lineNumber] = function
        }
    }

    return { file, functions in
        let spans = try functions.map(span(of:))
        var owned: [Int: XccovReport.Function] = [:]
        for (line, covered) in (byFile[file] ?? [:]).sorted(by: { $0.key < $1.key }) {
            let containing = spans.indices.filter {
                spans[$0].start.0 <= line && line <= spans[$0].end.0
            }
            guard
                let innermost = containing.min(by: {
                    spans[$0].end.0 - spans[$0].start.0 < spans[$1].end.0 - spans[$1].start.0
                }), owned[innermost] == nil
            else { continue }
            owned[innermost] = covered
        }
        return functions.indices.map { index in
            guard let covered = owned[index], covered.executableLines > 0 else { return nil }
            return LineCoverage(covered: covered.coveredLines, executable: covered.executableLines)
        }
    }
}

func lineCounts(of regions: [Region]) -> [Int: Int] {
    let code = regions.filter { $0.kind == 0 }
    let skipped = regions.filter { $0.kind == 2 }
    guard let body = code.first else { return [:] }

    var counts: [Int: Int] = [:]
    for line in body.start.line...body.end.line
    where !skipped.contains(where: { $0.start.line <= line && line <= $0.end.line }) {
        let starting = code.filter { $0.start.line == line }
        let open = code.filter { $0.start <= (line, 1) && $0.end > (line, 1) }
        let enclosing = open.max(by: { $0.start < $1.start })
        guard let count = (starting.map(\.count) + [enclosing?.count].compactMap { $0 }).max()
        else {
            continue
        }
        counts[line] = count
    }
    return counts
}

// llvm-cov records each closure as its own function, while xccov folds a closure's lines into
// the function that contains it; merging them keeps both formats on the same score.
func llvmCovLookup(_ report: LLVMCovReport) -> CoverageLookup {
    var byFile: [String: [[Region]]] = [:]
    for function in report.data.flatMap(\.functions) {
        let regions = function.regions.compactMap(Region.init)
        guard let file = function.filenames.first, !regions.isEmpty else { continue }
        byFile[canonicalPath(file), default: []].append(regions)
    }

    return { file, functions in
        let candidates = byFile[file] ?? []
        return try functions.map { function in
            let (start, end) = try span(of: function)
            let own = candidates.filter { $0[0].end == end && $0[0].start >= start }
            guard own.count == 1, let body = own.first?.first else { return nil }

            var counts: [Int: Int] = [:]
            for regions in candidates where regions[0].start >= body.start && regions[0].end <= end
            {
                counts.merge(lineCounts(of: regions), uniquingKeysWith: max)
            }
            guard !counts.isEmpty else { return nil }
            return LineCoverage(
                covered: counts.values.filter { $0 > 0 }.count, executable: counts.count)
        }
    }
}

func run(_ arguments: [String]) throws -> Int32 {
    var positional: [String] = []
    var options: [String: String] = [:]
    var index = 0
    while index < arguments.count {
        let argument = arguments[index]
        if ["--xccov", "--llvm-cov", "--threshold"].contains(argument), index + 1 < arguments.count
        {
            options[argument] = arguments[index + 1]
            index += 2
        } else {
            positional.append(argument)
            index += 1
        }
    }
    guard positional.count == 1, (options["--xccov"] == nil) != (options["--llvm-cov"] == nil)
    else {
        throw ReportError(description: usage)
    }
    let threshold = try options["--threshold"].map { value -> Double in
        guard let number = Double(value) else {
            throw ReportError(description: "--threshold expects a number, got '\(value)'.")
        }
        return number
    }

    let complexity = try decode(ComplexityReport.self, from: positional[0])
    let lookup: CoverageLookup
    if let path = options["--xccov"] {
        lookup = xccovLookup(try decode(XccovReport.self, from: path))
    } else if let path = options["--llvm-cov"] {
        lookup = llvmCovLookup(try decode(LLVMCovReport.self, from: path))
    } else {
        throw ReportError(description: usage)
    }

    var rows: [Row] = []
    var withoutCoverage = 0
    for file in complexity.files {
        let coverage = try lookup(canonicalPath(file.filePath), file.functions)
        for (function, lines) in zip(file.functions, coverage) {
            guard let lines else {
                withoutCoverage += 1
                continue
            }
            rows.append(
                Row(
                    file: displayPath(file.filePath), line: function.location.line,
                    name: function.name,
                    complexity: function.cyclomaticComplexity, coverage: lines.ratio))
        }
    }
    guard !rows.isEmpty else {
        throw ReportError(
            description:
                "No function matched the coverage report. Check that both reports describe the same checkout."
        )
    }
    rows.sort { ($0.crap, $1.file, $1.line) > ($1.crap, $0.file, $0.line) }

    print("| CRAP | Complexity | Coverage | Function | Location |")
    print("| ---: | ---: | ---: | --- | --- |")
    for row in rows {
        let cells = [
            String(format: "%.1f", row.crap), String(row.complexity),
            String(format: "%.0f%%", row.coverage * 100), "`\(row.name)`",
            "\(row.file):\(row.line)",
        ]
        print("| " + cells.joined(separator: " | ") + " |")
    }
    print("")
    print(
        "Scored functions: \(rows.count). Without a coverage record (not scored): \(withoutCoverage)."
    )

    guard let threshold else { return 0 }
    let failures = rows.filter { $0.crap > threshold }.count
    print("Above the threshold of \(String(format: "%g", threshold)): \(failures).")
    return failures == 0 ? 0 : 1
}

do {
    exit(try run(Array(CommandLine.arguments.dropFirst())))
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(2)
}
