/// Pairs the analyzed files with the files recorded in a baseline.
///
/// Reports carry absolute paths, so a baseline made in another checkout never
/// has the same strings. Files are paired by how many trailing path components
/// they share instead, on the strings alone: a baseline path is never opened.
enum PathMatcher {
    /// Maps an index into `current` to the index of its counterpart in `baseline`.
    ///
    /// Two files are paired only when each is the other's single best match;
    /// a tie leaves the file unpaired rather than comparing it with a guess.
    static func match(current: [String], baseline: [String]) -> [Int: Int] {
        let currentComponents = current.map(components)
        let baselineComponents = baseline.map(components)

        var baselineByFileName: [Substring: [Int]] = [:]
        for (index, parts) in baselineComponents.enumerated() {
            guard let fileName = parts.last else { continue }
            baselineByFileName[fileName, default: []].append(index)
        }
        var currentByFileName: [Substring: [Int]] = [:]
        for (index, parts) in currentComponents.enumerated() {
            guard let fileName = parts.last else { continue }
            currentByFileName[fileName, default: []].append(index)
        }

        var pairs: [Int: Int] = [:]
        for (fileName, currentIndices) in currentByFileName {
            guard let baselineIndices = baselineByFileName[fileName] else { continue }
            let score = { (c: Int, b: Int) in
                sharedSuffixLength(currentComponents[c], baselineComponents[b])
            }
            for c in currentIndices {
                guard
                    let b = singleBest(among: baselineIndices, by: { score(c, $0) }),
                    singleBest(among: currentIndices, by: { score($0, b) }) == c
                else { continue }
                pairs[c] = b
            }
        }
        return pairs
    }

    static func components(_ path: String) -> [Substring] {
        var result: [Substring] = []
        for part in path.split(separator: "/", omittingEmptySubsequences: true) {
            switch part {
            case ".":
                continue
            case "..":
                if let last = result.last, last != ".." {
                    result.removeLast()
                } else {
                    result.append(part)
                }
            default:
                result.append(part)
            }
        }
        return result
    }

    private static func sharedSuffixLength(_ lhs: [Substring], _ rhs: [Substring]) -> Int {
        zip(lhs.reversed(), rhs.reversed()).prefix { $0 == $1 }.count
    }

    private static func singleBest(among candidates: [Int], by score: (Int) -> Int) -> Int? {
        var best: Int?
        var bestScore = 0
        var isTied = false
        for candidate in candidates {
            let candidateScore = score(candidate)
            if candidateScore > bestScore {
                best = candidate
                bestScore = candidateScore
                isTied = false
            } else if candidateScore == bestScore {
                isTied = true
            }
        }
        return isTied ? nil : best
    }
}
