import Foundation

/// `--exclude` regexes; a file whose path matches any contributes nothing.
struct PathExclusion: Sendable {
    let patterns: [String]

    init(patterns: [String] = []) {
        self.patterns = patterns
    }

    func excludes(_ path: String) -> Bool {
        patterns.contains { path.range(of: $0, options: .regularExpression) != nil }
    }
}
