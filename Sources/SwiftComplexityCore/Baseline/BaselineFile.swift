import Foundation

/// A previous `--format json` report, read back to compare a later run against.
public struct BaselineFile: Sendable {
    /// Version of the tool that wrote the report. `nil` for reports written
    /// before the key existed (1.8.0 and earlier).
    public let toolVersion: String?

    public let files: [ComplexityResult]

    public init(toolVersion: String?, files: [ComplexityResult]) {
        self.toolVersion = toolVersion
        self.files = files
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
        let files: [ComplexityResult]
    }
}

public enum BaselineFileError: Error, Equatable {
    case notAComplexityReport
}
