import Foundation

/// `--exclude` regexes; a file whose path matches any contributes nothing.
public struct PathExclusion: Sendable {
    public let patterns: [String]

    public init(patterns: [String] = []) {
        self.patterns = patterns
    }

    public func excludes(_ path: String) -> Bool {
        patterns.contains { path.range(of: $0, options: .regularExpression) != nil }
    }
}
