import Foundation

/// A previous `--format json` report, read back to compare a later run against.
///
/// Only the fields the comparison reads are kept, so a report still decodes
/// when a version of the tool writes its other fields differently.
public struct BaselineFile: Sendable, Equatable {
    public struct File: Sendable, Equatable, Decodable {
        public let filePath: String
        public let functions: [Function]

        public init(filePath: String, functions: [Function]) {
            self.filePath = filePath
            self.functions = functions
        }
    }

    public struct Function: Sendable, Equatable, Decodable {
        public let signature: String
        public let enclosingTypeName: String?
        public let cyclomaticComplexity: Int
        public let cognitiveComplexity: Int

        public init(
            signature: String,
            enclosingTypeName: String?,
            cyclomaticComplexity: Int,
            cognitiveComplexity: Int
        ) {
            self.signature = signature
            self.enclosingTypeName = enclosingTypeName
            self.cyclomaticComplexity = cyclomaticComplexity
            self.cognitiveComplexity = cognitiveComplexity
        }
    }

    /// Version of the tool that wrote the report. `nil` for reports written
    /// before the key existed (1.8.0 and earlier).
    public let toolVersion: String?

    public let files: [File]

    public init(toolVersion: String?, files: [File]) {
        self.toolVersion = toolVersion
        self.files = files
    }

    /// A baseline made from the results of an earlier analysis in this process.
    public init(toolVersion: String?, results: [ComplexityResult]) {
        self.toolVersion = toolVersion
        self.files = results.map { result in
            File(
                filePath: result.filePath,
                functions: result.functions.map {
                    Function(
                        signature: $0.signature,
                        enclosingTypeName: $0.enclosingTypeName,
                        cyclomaticComplexity: $0.cyclomaticComplexity,
                        cognitiveComplexity: $0.cognitiveComplexity)
                })
        }
    }

    /// - Throws: `BaselineFileError.notAComplexityReport` when `data` is not
    ///   JSON or has no top-level `files`.
    public static func decode(from data: Data) throws -> BaselineFile {
        do {
            let report = try JSONDecoder().decode(Report.self, from: data)
            return BaselineFile(toolVersion: report.toolVersion, files: report.files)
        } catch is DecodingError {
            throw BaselineFileError.notAComplexityReport
        }
    }

    private struct Report: Decodable {
        let toolVersion: String?
        let files: [File]
    }
}

extension BaselineFile.Function {
    func complexity(for metric: SuppressedMetric) -> Int? {
        switch metric {
        case .cyclomatic: return cyclomaticComplexity
        case .cognitive: return cognitiveComplexity
        case .lcom4, .coupling: return nil
        }
    }
}

public enum BaselineFileError: Error, Equatable {
    case notAComplexityReport
}
