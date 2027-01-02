import Foundation
import MCP
import SwiftComplexityCore

/// Handles the `analyze_complexity` tool — analyzes Swift files/directories on disk.
enum AnalyzeComplexityHandler {
    // swift-complexity:disable cyclomatic
    static func handle(_ arguments: [String: Value]?) async -> CallTool.Result {
        // Extract required parameter
        guard let paths = ParamExtractor.stringArray("paths", from: arguments),
            !paths.isEmpty
        else {
            return .init(
                content: [
                    .text(
                        text: "Error: 'paths' parameter is required and must be a non-empty array",
                        annotations: nil, _meta: nil)
                ],
                isError: true)
        }

        // Extract optional parameters
        let recursive = ParamExtractor.bool("recursive", from: arguments)
        let exclude = ParamExtractor.stringArray("exclude", from: arguments) ?? []
        let threshold = ParamExtractor.int("threshold", from: arguments)
        let configPath = ParamExtractor.string("config_path", from: arguments)
        let formatString = ParamExtractor.string("format", from: arguments) ?? "json"
        let cyclomaticOnly = ParamExtractor.bool("cyclomatic_only", from: arguments)
        let cognitiveOnly = ParamExtractor.bool("cognitive_only", from: arguments)
        let lcom4 = ParamExtractor.bool("lcom4", from: arguments)
        let explain = ParamExtractor.bool("explain", from: arguments)
        let indexStorePath = ParamExtractor.string("index_store_path", from: arguments)
        let toolchainPath = ParamExtractor.string("toolchain_path", from: arguments)

        // Validate mutually exclusive flags
        if cyclomaticOnly && cognitiveOnly {
            return .init(
                content: [
                    .text(
                        text:
                            "Error: 'cyclomatic_only' and 'cognitive_only' are mutually exclusive",
                        annotations: nil, _meta: nil)
                ],
                isError: true)
        }

        // Validate LCOM4 options
        if lcom4 && indexStorePath == nil {
            return .init(
                content: [
                    .text(
                        text: "Error: 'index_store_path' is required when 'lcom4' is true",
                        annotations: nil, _meta: nil)
                ],
                isError: true)
        }

        // Load per-type threshold configuration (if provided)
        let configuration: ThresholdConfiguration
        if let configPath {
            do {
                configuration = try ThresholdConfiguration.load(fromFileAtPath: configPath)
            } catch {
                return .init(
                    content: [
                        .text(
                            text: "Error: \(error.localizedDescription)", annotations: nil,
                            _meta: nil)
                    ], isError: true)
            }
        } else {
            configuration = .empty
        }

        let format: OutputFormat = formatString == "text" ? .text : .json

        do {
            // Create analyzer
            let analyzer: ComplexityAnalyzer
            if lcom4, let indexStorePath = indexStorePath {
                let toolchainURL = toolchainPath.map { URL(fileURLWithPath: $0) }
                analyzer = try ComplexityAnalyzer(
                    indexStorePath: URL(fileURLWithPath: indexStorePath),
                    toolchainPath: toolchainURL,
                    recordsContributions: explain,
                    excludePatterns: exclude
                )
            } else {
                analyzer = try ComplexityAnalyzer(recordsContributions: explain)
            }

            // Process files
            let fileProcessor = FileProcessor(analyzer: analyzer)
            let processingOptions = ProcessingOptions(
                recursive: recursive,
                excludePatterns: exclude,
                verbose: false
            )

            var results = try await fileProcessor.processFiles(
                at: paths, options: processingOptions)

            let outputOptions = OutputOptions(
                showCyclomaticOnly: cyclomaticOnly,
                showCognitiveOnly: cognitiveOnly,
                showLCOM4: lcom4,
                threshold: threshold,
                thresholdConfiguration: configuration
            )

            // Apply threshold filtering (per-type config and/or global threshold)
            if threshold != nil || !configuration.isEmpty {
                results = filterByThreshold(
                    results: results, threshold: threshold, configuration: configuration,
                    metrics: outputOptions.gatedMetrics)
            }

            let formatter = OutputFormatter()
            let output = formatter.format(results: results, format: format, options: outputOptions)

            var content: [Tool.Content] = [.text(text: output, annotations: nil, _meta: nil)]
            if analyzer.indexStoreIsEmpty, let indexStorePath {
                content.append(
                    .text(
                        text: IndexStoreGuidance.emptyStoreWarning(path: indexStorePath),
                        annotations: nil, _meta: nil))
            }
            return .init(content: content, isError: false)

        } catch {
            return .init(
                content: [
                    .text(
                        text: "Error: \(error.localizedDescription)", annotations: nil, _meta: nil)
                ], isError: true)
        }
    }

    private static func filterByThreshold(
        results: [ComplexityResult],
        threshold: Int?,
        configuration: ThresholdConfiguration,
        metrics: Set<SuppressedMetric>
    ) -> [ComplexityResult] {
        results.compactMap { result in
            let filteredFunctions = result.functions.filter { function in
                configuration.isExceeded(function, fallback: threshold, metrics: metrics)
            }

            // Threshold only filters functions; cohesion data is always preserved
            guard !filteredFunctions.isEmpty || result.classCohesions?.isEmpty == false else {
                return nil
            }

            return ComplexityResult(
                filePath: result.filePath,
                functions: filteredFunctions,
                classCohesions: result.classCohesions
            )
        }
    }
}
