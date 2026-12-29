import Foundation

public struct OutputOptions {
    public let showCyclomaticOnly: Bool
    public let showCognitiveOnly: Bool
    public let showLCOM4: Bool
    public let threshold: Int?
    /// Per-type threshold configuration. When set, Xcode diagnostics resolve a
    /// per-function threshold from the function's enclosing type.
    public let thresholdConfiguration: ThresholdConfiguration?

    /// When set, only violations that are new or worse than the baseline are
    /// reported, each with the value the baseline recorded.
    public let baselineComparison: BaselineComparison?

    public init(
        showCyclomaticOnly: Bool = false,
        showCognitiveOnly: Bool = false,
        showLCOM4: Bool = false,
        threshold: Int? = nil,
        thresholdConfiguration: ThresholdConfiguration? = nil,
        baselineComparison: BaselineComparison? = nil
    ) {
        self.showCyclomaticOnly = showCyclomaticOnly
        self.showCognitiveOnly = showCognitiveOnly
        self.showLCOM4 = showLCOM4
        self.threshold = threshold
        self.thresholdConfiguration = thresholdConfiguration
        self.baselineComparison = baselineComparison
    }

    /// Function-level metrics that take part in threshold judgments (result
    /// filtering, exit code, Xcode diagnostics, SARIF results).
    /// `showCyclomaticOnly` / `showCognitiveOnly` narrow it to one metric so
    /// the other metric can neither fail nor annotate a run.
    public var gatedMetrics: Set<SuppressedMetric> {
        if showCyclomaticOnly { return [.cyclomatic] }
        if showCognitiveOnly { return [.cognitive] }
        return SuppressedMetric.functionLevel
    }

    /// The metrics of `function` to report as violations: those that reach
    /// `threshold`, narrowed to the new or worsened ones when a baseline is
    /// compared. Text breakdowns, Xcode diagnostics and SARIF results all ask
    /// here so they cannot disagree.
    func reportedMetrics(
        of function: FunctionComplexity, in filePath: String, threshold: Int
    ) -> Set<SuppressedMetric> {
        let exceeding = function.exceedingMetrics(threshold: threshold, among: gatedMetrics)
        guard let baselineComparison else { return exceeding }
        let changes = baselineComparison.changes(for: function, in: filePath)
        return exceeding.filter { changes[$0] != nil }
    }
}

public class OutputFormatter {
    public init() {}

    public func format(results: [ComplexityResult], format: OutputFormat, options: OutputOptions)
        -> String
    {
        switch format {
        case .text:
            return formatAsText(results: results, options: options)
        case .json:
            return formatAsJSON(results: results, options: options)
        case .xml:
            return formatAsXML(results: results, options: options)
        case .xcode:
            return formatAsXcodeDiagnostics(results: results, options: options)
        case .sarif:
            return formatAsSARIF(results: results, options: options)
        }
    }

    private func formatAsText(results: [ComplexityResult], options: OutputOptions) -> String {
        var sections = results.compactMap { result -> String? in
            guard
                !result.functions.isEmpty || result.classCohesions != nil
                    || !(result.typeCouplings ?? []).isEmpty
            else { return nil }

            var parts: [String] = ["File: \(result.filePath)"]

            if let complexitySection = formatComplexitySection(result: result, options: options) {
                parts.append(complexitySection)
            }

            if let baselineSection = formatBaselineSection(result: result, options: options) {
                parts.append(baselineSection)
            }

            if let breakdownSection = formatBreakdownSection(result: result, options: options) {
                parts.append(breakdownSection)
            }

            if let cohesionSection = formatCohesionSection(result: result, options: options) {
                parts.append(cohesionSection)
            }

            if let couplingSection = formatCouplingSection(result: result) {
                parts.append(couplingSection)
            }

            return parts.joined(separator: "\n")
        }

        if let hotspotSection = formatHotspotSection(results: results, options: options) {
            sections.append(hotspotSection)
        }

        return sections.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Formats the complexity table section
    private func formatComplexitySection(
        result: ComplexityResult,
        options: OutputOptions
    ) -> String? {
        guard !result.functions.isEmpty else { return nil }

        var output = formatTableHeader(options: options)
        output += formatTableSeparator(options: options)
        for function in result.functions {
            output += formatTableRow(function: function, options: options)
        }
        output += formatTableSeparator(options: options)
        output += formatSummary(summary: result.summary, options: options)
        return output
    }

    /// Lists, per function, the constructs behind each complexity value.
    /// Present only when the analyzer recorded contributions.
    private func formatBaselineSection(
        result: ComplexityResult,
        options: OutputOptions
    ) -> String? {
        guard let comparison = options.baselineComparison else { return nil }
        let lines = result.functions.flatMap { function in
            comparison.metricChanges(for: function, in: result.filePath).map { entry in
                let subject = "  \(function.name) (line \(function.location.line)): "
                let metric = entry.metric.rawValue
                switch entry.change {
                case .worsened(let previous):
                    return subject + "\(metric) \(previous) → \(entry.value) (worsened)"
                case .new(let previous?):
                    return subject
                        + "\(metric) \(previous) → \(entry.value) (new, was below threshold)"
                case .new(nil):
                    return subject + "\(metric) \(entry.value) (new)"
                }
            }
        }
        guard !lines.isEmpty else { return nil }
        return "Compared with baseline:\n" + lines.joined(separator: "\n") + "\n"
    }

    private func formatBreakdownSection(
        result: ComplexityResult,
        options: OutputOptions
    ) -> String? {
        let blocks = result.functions.compactMap { function -> String? in
            guard let breakdown = function.contributions else { return nil }
            return formatBreakdown(
                breakdown, of: function, in: result.filePath, options: options)
        }
        guard !blocks.isEmpty else { return nil }
        return "Contributions:\n" + blocks.joined(separator: "\n")
    }

    private func formatBreakdown(
        _ breakdown: ComplexityBreakdown,
        of function: FunctionComplexity,
        in filePath: String,
        options: OutputOptions
    ) -> String {
        let threshold =
            options.thresholdConfiguration?.threshold(
                forTypeName: function.enclosingTypeName, fallback: options.threshold)
            ?? options.threshold
        let reached =
            threshold.map {
                options.reportedMetrics(of: function, in: filePath, threshold: $0)
            } ?? []

        var lines = ["\(function.name) (line \(function.location.line))"]
        if options.gatedMetrics.contains(.cognitive) {
            let nesting = breakdown.cognitive.reduce(0) { $0 + ($1.nesting ?? 0) }
            lines.append(
                "  cognitive \(function.cognitiveComplexity), \(nesting) from nesting"
                    + thresholdNote(.cognitive, reached: reached, threshold: threshold))
            lines += breakdown.cognitive.map(formatContribution)
        }
        if options.gatedMetrics.contains(.cyclomatic) {
            lines.append(
                "  cyclomatic \(function.cyclomaticComplexity), 1 is the base value"
                    + thresholdNote(.cyclomatic, reached: reached, threshold: threshold))
            lines += breakdown.cyclomatic.map(formatContribution)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func thresholdNote(
        _ metric: SuppressedMetric, reached: Set<SuppressedMetric>, threshold: Int?
    ) -> String {
        guard let threshold, reached.contains(metric) else { return "" }
        return " (threshold \(threshold) reached)"
    }

    private func formatContribution(_ contribution: ComplexityContribution) -> String {
        let position = "\(contribution.location.line):\(contribution.location.column)"
            .padding(toLength: 8, withPad: " ", startingAt: 0)
        let construct = contribution.construct.rawValue.padding(
            toLength: 7, withPad: " ", startingAt: 0)
        let nesting =
            (contribution.nesting ?? 0) > 0 ? " (nesting \(contribution.nesting ?? 0))" : ""
        return "    \(position) \(construct) +\(contribution.points)\(nesting)"
    }

    /// Formats the cohesion table section
    private func formatCohesionSection(
        result: ComplexityResult,
        options: OutputOptions
    ) -> String? {
        guard let classCohesions = result.classCohesions else { return nil }

        var output = formatCohesionTable(classCohesions: classCohesions)
        if let summary = result.cohesionSummary {
            output += formatCohesionSummary(summary: summary)
        }
        let groupBlocks = classCohesions.compactMap(formatCohesionGroups)
        if !groupBlocks.isEmpty {
            output += "\nLCOM4 groups:\n" + groupBlocks.joined(separator: "\n")
        }
        return output
    }

    /// Formats the type coupling table section
    private func formatCouplingSection(result: ComplexityResult) -> String? {
        guard let couplings = result.typeCouplings, !couplings.isEmpty else { return nil }

        var output = "Type Coupling:\n"
        let separator = "+----------------------+----------+--------+---------+-------------+\n"
        let nameColumn = "Type".padding(toLength: 20, withPad: " ", startingAt: 0)
        output += "| \(nameColumn) | Kind     | Fan-In | Fan-Out | Instability |\n"
        output += separator
        for coupling in couplings {
            let name = coupling.name.padding(toLength: 20, withPad: " ", startingAt: 0)
            let kind = coupling.kind.rawValue.padding(toLength: 8, withPad: " ", startingAt: 0)
            let fanIn = String(coupling.fanIn).padding(toLength: 6, withPad: " ", startingAt: 0)
            let fanOut = String(coupling.fanOut).padding(toLength: 7, withPad: " ", startingAt: 0)
            let instability = (coupling.instability.map { String(format: "%.2f", $0) } ?? "-")
                .padding(toLength: 11, withPad: " ", startingAt: 0)
            output += "| \(name) | \(kind) | \(fanIn) | \(fanOut) | \(instability) |\n"
        }
        output += separator
        if let summary = result.couplingSummary {
            output +=
                "Total: \(summary.totalTypes) types, "
                + "Max Fan-In: \(summary.maxFanIn), Max Fan-Out: \(summary.maxFanOut), "
                + "Average Fan-Out: \(String(format: "%.1f", summary.averageFanOut))\n"
        }
        return output
    }

    /// Formats the global hotspot ranking. Requires both a complexity
    /// threshold (violations are undefined without one) and coupling data
    /// (the ranking axis), and stays silent when there are no violations.
    private func formatHotspotSection(results: [ComplexityResult], options: OutputOptions)
        -> String?
    {
        let couplingRan = results.contains { $0.typeCouplings != nil }
        let hasThreshold =
            options.threshold != nil || !(options.thresholdConfiguration ?? .empty).isEmpty
        guard couplingRan, hasThreshold else { return nil }

        let hotspots = HotspotRanker.rank(
            results: results,
            configuration: options.thresholdConfiguration ?? .empty,
            fallbackThreshold: options.threshold,
            metrics: options.gatedMetrics)
        guard !hotspots.isEmpty else { return nil }

        var output = "Hotspots (complexity violations x fan-in):\n"
        let separator =
            "+----+----------------------+----------------------+--------+-------+-------+\n"
        output += "| #  | Function             | Type                 | Fan-In | Cyclo | Cogn  |\n"
        output += separator
        for (rank, hotspot) in hotspots.enumerated() {
            let index = String(rank + 1).padding(toLength: 2, withPad: " ", startingAt: 0)
            let name = hotspot.function.name.padding(toLength: 20, withPad: " ", startingAt: 0)
            let type = (hotspot.function.enclosingTypeName ?? "-")
                .padding(toLength: 20, withPad: " ", startingAt: 0)
            let fanIn = String(hotspot.typeFanIn).padding(toLength: 6, withPad: " ", startingAt: 0)
            let cyclo = String(hotspot.function.cyclomaticComplexity)
                .padding(toLength: 5, withPad: " ", startingAt: 0)
            let cogn = String(hotspot.function.cognitiveComplexity)
                .padding(toLength: 5, withPad: " ", startingAt: 0)
            output += "| \(index) | \(name) | \(type) | \(fanIn) | \(cyclo) | \(cogn) |\n"
        }
        output += separator
        return output
    }

    private func formatTableHeader(options: OutputOptions) -> String {
        let functionColumn = "Function/Method".padding(toLength: 20, withPad: " ", startingAt: 0)

        if options.showCyclomaticOnly {
            return "| \(functionColumn) | Cyclomatic |\n"
        } else if options.showCognitiveOnly {
            return "| \(functionColumn) | Cognitive  |\n"
        } else {
            return "| \(functionColumn) | Cyclomatic | Cognitive  |\n"
        }
    }

    private func formatTableSeparator(options: OutputOptions) -> String {
        if options.showCyclomaticOnly || options.showCognitiveOnly {
            return "+----------------------+------------+\n"
        } else {
            return "+----------------------+------------+------------+\n"
        }
    }

    private func formatTableRow(function: FunctionComplexity, options: OutputOptions) -> String {
        let name = function.name.padding(toLength: 20, withPad: " ", startingAt: 0)

        if options.showCyclomaticOnly {
            let cyclomatic = String(function.cyclomaticComplexity).padding(
                toLength: 10, withPad: " ", startingAt: 0)
            return "| \(name) | \(cyclomatic) |\n"
        } else if options.showCognitiveOnly {
            let cognitive = String(function.cognitiveComplexity).padding(
                toLength: 10, withPad: " ", startingAt: 0)
            return "| \(name) | \(cognitive) |\n"
        } else {
            let cyclomatic = String(function.cyclomaticComplexity).padding(
                toLength: 10, withPad: " ", startingAt: 0)
            let cognitive = String(function.cognitiveComplexity).padding(
                toLength: 10, withPad: " ", startingAt: 0)
            return "| \(name) | \(cyclomatic) | \(cognitive) |\n"
        }
    }

    private func formatSummary(summary: FileSummary, options: OutputOptions) -> String {
        let total = "Total: \(summary.totalFunctions) functions"

        if options.showCyclomaticOnly {
            let avgCyclomatic = String(format: "%.1f", summary.averageCyclomaticComplexity)
            return "\(total), Average Cyclomatic: \(avgCyclomatic)\n"
        } else if options.showCognitiveOnly {
            let avgCognitive = String(format: "%.1f", summary.averageCognitiveComplexity)
            return "\(total), Average Cognitive: \(avgCognitive)\n"
        } else {
            let avgCyclomatic = String(format: "%.1f", summary.averageCyclomaticComplexity)
            let avgCognitive = String(format: "%.1f", summary.averageCognitiveComplexity)
            return
                "\(total), Average Cyclomatic: \(avgCyclomatic), Average Cognitive: \(avgCognitive)\n"
        }
    }

    // MARK: - LCOM4 Cohesion Formatting

    private func formatCohesionTable(classCohesions: [ClassCohesion]) -> String {
        var output = "Class Cohesion (LCOM4):\n"
        output += formatCohesionTableHeader()
        output += formatCohesionTableSeparator()

        for cohesion in classCohesions {
            output += formatCohesionTableRow(cohesion: cohesion)
        }

        output += formatCohesionTableSeparator()
        return output
    }

    private func formatCohesionGroups(of cohesion: ClassCohesion) -> String? {
        guard let groups = cohesion.groups else { return nil }
        var lines = ["\(cohesion.name) (line \(cohesion.location.line))"]
        for (index, group) in groups.enumerated() {
            let uses =
                group.properties.isEmpty
                ? "" : ", using \(group.properties.joined(separator: ", "))"
            lines.append("  \(index + 1). \(group.methods.joined(separator: ", "))\(uses)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func formatCohesionTableHeader() -> String {
        let nameColumn = "Class/Struct".padding(toLength: 25, withPad: " ", startingAt: 0)
        return "| \(nameColumn) | Type   | LCOM4 | Methods | Properties | Cohesion   |\n"
    }

    private func formatCohesionTableSeparator() -> String {
        return
            "+---------------------------+--------+-------+---------+------------+------------+\n"
    }

    private func formatCohesionTableRow(cohesion: ClassCohesion) -> String {
        let name = cohesion.name.padding(toLength: 25, withPad: " ", startingAt: 0)
        let type = cohesion.type.rawValue.padding(toLength: 6, withPad: " ", startingAt: 0)
        let lcom4 = String(cohesion.lcom4).padding(toLength: 5, withPad: " ", startingAt: 0)
        let methods = String(cohesion.methodCount).padding(toLength: 7, withPad: " ", startingAt: 0)
        let properties = String(cohesion.propertyCount).padding(
            toLength: 10, withPad: " ", startingAt: 0)
        let cohesionLevel = cohesion.cohesionLevel.rawValue.padding(
            toLength: 10, withPad: " ", startingAt: 0)

        return "| \(name) | \(type) | \(lcom4) | \(methods) | \(properties) | \(cohesionLevel) |\n"
    }

    private func formatCohesionSummary(summary: CohesionSummary) -> String {
        let avgLCOM4 = String(format: "%.2f", summary.averageLCOM4)
        return
            "Total: \(summary.totalClasses) classes, Average LCOM4: \(avgLCOM4), Low cohesion: \(summary.classesWithLowCohesion)\n"
    }

    private func formatAsJSON(results: [ComplexityResult], options: OutputOptions) -> String {
        do {
            return try ComplexityReport(
                toolVersion: SwiftComplexityVersion.current, files: results,
                comparison: options.baselineComparison
            ).encodedString()
        } catch {
            return "{\"error\": \"Failed to encode JSON: \(error.localizedDescription)\"}"
        }
    }

    private func formatAsXML(results: [ComplexityResult], options: OutputOptions) -> String {
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<complexity-report>\n"
        for result in results {
            xml += xmlFileElement(result)
        }
        if let comparison = options.baselineComparison {
            xml += xmlBaselineComparison(comparison)
        }
        xml += "</complexity-report>\n"
        return xml
    }

    private func xmlFileElement(_ result: ComplexityResult) -> String {
        var xml = "  <file path=\"\(xmlEscape(result.filePath))\">\n"

        // Function complexity
        if !result.functions.isEmpty {
            for function in result.functions {
                xml += xmlFunctionElement(function)
            }
            xml += xmlFunctionSummary(result.summary)
        }

        // Class cohesion (LCOM4)
        if let classCohesions = result.classCohesions {
            for cohesion in classCohesions {
                xml += xmlClassElement(cohesion)
            }
            if let cohesionSummary = result.cohesionSummary {
                xml += xmlCohesionSummary(cohesionSummary)
            }
        }

        xml += "  </file>\n"
        return xml
    }

    private func xmlBaselineComparison(_ comparison: BaselineComparison) -> String {
        var xml = "  <baseline-comparison new=\"\(comparison.newCount)\" "
        xml += "worsened=\"\(comparison.worsenedCount)\" "
        xml += "tolerated=\"\(comparison.toleratedCount)\">\n"
        for regression in comparison.regressions {
            let function = regression.function
            for entry in comparison.metricChanges(for: function, in: regression.filePath) {
                xml += "    <regression file=\"\(xmlEscape(regression.filePath))\" "
                xml += "name=\"\(xmlEscape(function.name))\" "
                xml += "line=\"\(function.location.line)\" "
                xml += "metric=\"\(entry.metric.rawValue)\" "
                xml += "value=\"\(entry.value)\" "
                if let previous = entry.change.previous {
                    xml += "baseline-value=\"\(previous)\" "
                }
                xml += "kind=\"\(entry.change.kind)\"/>\n"
            }
        }
        xml += "  </baseline-comparison>\n"
        return xml
    }

    private func xmlFunctionElement(_ function: FunctionComplexity) -> String {
        var xml = "    <function name=\"\(xmlEscape(function.name))\" "
        xml += "signature=\"\(xmlEscape(function.signature))\" "
        if let enclosingTypeName = function.enclosingTypeName {
            xml += "enclosing-type=\"\(xmlEscape(enclosingTypeName))\" "
        }
        xml += "line=\"\(function.location.line)\" "
        xml += "column=\"\(function.location.column)\""
        if let endLocation = function.endLocation {
            xml += " end-line=\"\(endLocation.line)\" end-column=\"\(endLocation.column)\""
        }
        xml += ">\n"
        xml +=
            "      <cyclomatic-complexity>\(function.cyclomaticComplexity)</cyclomatic-complexity>\n"
        xml +=
            "      <cognitive-complexity>\(function.cognitiveComplexity)</cognitive-complexity>\n"
        if let breakdown = function.contributions {
            xml += "      <contributions>\n"
            xml += xmlContributions(breakdown.cyclomatic, element: "cyclomatic")
            xml += xmlContributions(breakdown.cognitive, element: "cognitive")
            xml += "      </contributions>\n"
        }
        xml += "    </function>\n"
        return xml
    }

    private func xmlContributions(_ contributions: [ComplexityContribution], element: String)
        -> String
    {
        let entries = contributions.map { contribution in
            var xml = "          <contribution "
            xml += "construct=\"\(xmlEscape(contribution.construct.rawValue))\" "
            xml += "line=\"\(contribution.location.line)\" "
            xml += "column=\"\(contribution.location.column)\" "
            xml += "points=\"\(contribution.points)\""
            if let nesting = contribution.nesting {
                xml += " nesting=\"\(nesting)\""
            }
            return xml + "/>\n"
        }.joined()
        return "        <\(element)>\n\(entries)        </\(element)>\n"
    }

    private func xmlFunctionSummary(_ summary: FileSummary) -> String {
        var xml = "    <summary>\n"
        xml += "      <total-functions>\(summary.totalFunctions)</total-functions>\n"
        xml +=
            "      <average-cyclomatic-complexity>\(summary.averageCyclomaticComplexity)</average-cyclomatic-complexity>\n"
        xml +=
            "      <average-cognitive-complexity>\(summary.averageCognitiveComplexity)</average-cognitive-complexity>\n"
        xml +=
            "      <max-cyclomatic-complexity>\(summary.maxCyclomaticComplexity)</max-cyclomatic-complexity>\n"
        xml +=
            "      <max-cognitive-complexity>\(summary.maxCognitiveComplexity)</max-cognitive-complexity>\n"
        xml += "    </summary>\n"
        return xml
    }

    private func xmlClassElement(_ cohesion: ClassCohesion) -> String {
        var xml = "    <class name=\"\(xmlEscape(cohesion.name))\" "
        xml += "type=\"\(cohesion.type.rawValue)\" "
        xml += "line=\"\(cohesion.location.line)\" "
        xml += "column=\"\(cohesion.location.column)\">\n"
        xml += "      <lcom4>\(cohesion.lcom4)</lcom4>\n"
        xml += "      <method-count>\(cohesion.methodCount)</method-count>\n"
        xml += "      <property-count>\(cohesion.propertyCount)</property-count>\n"
        xml += "      <cohesion-level>\(cohesion.cohesionLevel.rawValue)</cohesion-level>\n"
        if let groups = cohesion.groups {
            xml += "      <groups>\n"
            for group in groups {
                xml += "        <group>\n"
                xml += group.methods.map { "          <method>\(xmlEscape($0))</method>\n" }
                    .joined()
                xml += group.properties.map { "          <property>\(xmlEscape($0))</property>\n" }
                    .joined()
                xml += "        </group>\n"
            }
            xml += "      </groups>\n"
        }
        xml += "    </class>\n"
        return xml
    }

    private func xmlCohesionSummary(_ summary: CohesionSummary) -> String {
        var xml = "    <cohesion-summary>\n"
        xml += "      <total-classes>\(summary.totalClasses)</total-classes>\n"
        xml += "      <average-lcom4>\(summary.averageLCOM4)</average-lcom4>\n"
        xml += "      <max-lcom4>\(summary.maxLCOM4)</max-lcom4>\n"
        xml +=
            "      <low-cohesion-classes>\(summary.classesWithLowCohesion)</low-cohesion-classes>\n"
        xml += "    </cohesion-summary>\n"
        return xml
    }

    private func xmlEscape(_ string: String) -> String {
        return
            string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    // MARK: - Xcode Diagnostics Format

    private func formatAsXcodeDiagnostics(results: [ComplexityResult], options: OutputOptions)
        -> String
    {
        let configuration = options.thresholdConfiguration

        let complexityDiagnostics = results.flatMap { result in
            result.functions.compactMap { function -> String? in
                // Resolve a per-function threshold from the enclosing type, falling
                // back to --threshold and finally the Xcode default of 10.
                let resolved =
                    configuration?.threshold(
                        forTypeName: function.enclosingTypeName, fallback: options.threshold)
                    ?? options.threshold
                let threshold = resolved ?? 10
                return createComplexityDiagnostic(
                    for: function, in: result.filePath, threshold: threshold, options: options)
            }
        }

        let cohesionDiagnostics = results.flatMap { result in
            (result.classCohesions ?? []).compactMap { cohesion in
                createCohesionDiagnostic(for: cohesion, in: result.filePath)
            }
        }

        let allDiagnostics = complexityDiagnostics + cohesionDiagnostics
        return allDiagnostics.isEmpty ? "" : allDiagnostics.joined(separator: "\n") + "\n"
    }

    /// Creates a complexity diagnostic message
    ///
    /// A metric suppressed via `// swift-complexity:disable`, or left out of
    /// `metrics` by `--cyclomatic-only` / `--cognitive-only`, is excluded from
    /// the exceedance and severity checks below, but both raw values are
    /// always shown in the message — the judgment is skipped, the underlying
    /// numbers are never hidden.
    private func createComplexityDiagnostic(
        for function: FunctionComplexity,
        in filePath: String,
        threshold: Int,
        options: OutputOptions
    ) -> String? {
        let exceeding = options.reportedMetrics(of: function, in: filePath, threshold: threshold)
        guard !exceeding.isEmpty else { return nil }

        let severity =
            exceeding.contains { (function.complexity(for: $0) ?? 0) > threshold * 2 }
            ? "error" : "warning"
        let message =
            "Function '\(function.name)' has high complexity (Cyclomatic: \(function.cyclomaticComplexity), Cognitive: \(function.cognitiveComplexity), Threshold: \(threshold))"

        return
            "\(filePath):\(function.location.line):\(function.location.column): \(severity): \(message)"
            + baselineNote(for: function, in: filePath, options: options)
    }

    private func baselineNote(
        for function: FunctionComplexity, in filePath: String, options: OutputOptions
    ) -> String {
        guard let comparison = options.baselineComparison else { return "" }
        let notes = comparison.metricChanges(for: function, in: filePath).map { entry in
            guard let previous = entry.change.previous else {
                return "\(entry.metric.rawValue) new"
            }
            return "\(entry.metric.rawValue) \(previous) → \(entry.value)"
        }
        return notes.isEmpty ? "" : " [baseline: \(notes.joined(separator: ", "))]"
    }

    /// Creates a cohesion diagnostic message
    ///
    /// A type suppressed via `// swift-complexity:disable` emits no
    /// diagnostic; its LCOM4 value stays visible in the other output formats.
    private func createCohesionDiagnostic(
        for cohesion: ClassCohesion,
        in filePath: String
    ) -> String? {
        guard !cohesion.isSuppressed(.lcom4), cohesion.cohesionLevel == .low else { return nil }

        let severity = cohesion.lcom4 >= 5 ? "error" : "warning"
        let message =
            "\(cohesion.type.rawValue.capitalized) '\(cohesion.name)' has low cohesion (LCOM4: \(cohesion.lcom4), Level: \(cohesion.cohesionLevel.rawValue))"

        return
            "\(filePath):\(cohesion.location.line):\(cohesion.location.column): \(severity): \(message)"
    }
}
