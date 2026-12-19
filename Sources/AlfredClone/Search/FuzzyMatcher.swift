import Foundation

struct FuzzyMatcher {
    /// Returns a score when `query` matches `candidate`, nil otherwise.
    /// Higher is better.
    static func score(query: String, candidate: String) -> Int? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let c = candidate.lowercased()
        guard !q.isEmpty else { return 0 }
        guard !c.isEmpty else { return nil }

        if c == q { return 5000 }

        if c.hasPrefix(q) {
            return 4000 - min(400, c.count - q.count)
        }

        // Word-prefix match: "ps" -> "Adobe Photoshop"
        let words = c.split(whereSeparator: { " -_./()[]".contains($0) })
        for word in words where word.hasPrefix(q) {
            return 3200 - min(300, c.count - q.count)
        }

        // Acronym match: "as" -> "App Store"
        let initials = words.compactMap { $0.first }.map(String.init).joined()
        if !initials.isEmpty, initials.hasPrefix(q) {
            return 3000
        }

        // Substring match
        if let range = c.range(of: q) {
            let pos = c.distance(from: c.startIndex, to: range.lowerBound)
            return 2400 - min(300, pos * 6) - min(200, c.count - q.count)
        }

        // Ordered subsequence match
        let cChars = Array(c)
        let qChars = Array(q)
        var qi = 0
        var score = 0
        var lastMatch = -2
        var firstMatch = -1
        for (i, ch) in cChars.enumerated() {
            guard qi < qChars.count else { break }
            if ch == qChars[qi] {
                if firstMatch < 0 { firstMatch = i }
                score += 12
                if i == lastMatch + 1 { score += 18 }
                if i == 0 { score += 24 }
                if i > 0 && " -_./".contains(cChars[i - 1]) { score += 14 }
                lastMatch = i
                qi += 1
            }
        }
        guard qi == qChars.count else { return nil }
        score += 300
        score -= min(150, firstMatch * 3)
        score -= min(200, cChars.count - qChars.count)
        return max(score, 1)
    }

    static func matches(query: String, candidate: String) -> Bool {
        score(query: query, candidate: candidate) != nil
    }
}
