import Foundation

struct FuzzyMatcher {
    /// 预计算后的候选词，避免每次按键重复做小写化、分词和首字母拼装。
    struct Prepared: Hashable {
        let lower: String
        let words: [String]
        let initials: String
    }

    static func prepare(_ candidate: String) -> Prepared {
        let lower = candidate.lowercased()
        let words = lower.split(whereSeparator: { " -_./()[]".contains($0) }).map(String.init)
        let initials = words.compactMap { $0.first }.map(String.init).joined()
        return Prepared(lower: lower, words: words, initials: initials)
    }

    static func normalizedQuery(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Returns a score when `query` matches `candidate`, nil otherwise.
    /// Higher is better.
    static func score(query: String, candidate: String) -> Int? {
        score(normalizedQuery: normalizedQuery(query), prepared: prepare(candidate))
    }

    static func score(query: String, prepared: Prepared) -> Int? {
        score(normalizedQuery: normalizedQuery(query), prepared: prepared)
    }

    static func score(normalizedQuery q: String, prepared: Prepared) -> Int? {
        guard !q.isEmpty else { return 0 }
        let c = prepared.lower
        guard !c.isEmpty else { return nil }

        if c == q { return 5000 }

        if c.hasPrefix(q) {
            return 4000 - min(400, c.count - q.count)
        }

        // Word-prefix match: "ph" -> "Adobe Photoshop"
        for word in prepared.words where word.hasPrefix(q) {
            return 3200 - min(300, c.count - q.count)
        }

        // Acronym match: "as" -> "App Store"
        if !prepared.initials.isEmpty, prepared.initials.hasPrefix(q) {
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

    /// 返回 query 在 candidate 中命中的字符下标（针对原字符串），用于结果高亮。
    /// 连续/子串匹配会整段高亮；否则按顺序高亮子序列命中的字符。
    static func highlightIndices(query: String, candidate: String) -> [Int] {
        let q = normalizedQuery(query)
        guard !q.isEmpty else { return [] }

        let originalChars = Array(candidate)
        let loweredChars = Array(candidate.lowercased())
        // 少数语言小写化会改变字符数，此时无法安全映射回原下标，直接放弃高亮。
        guard loweredChars.count == originalChars.count else { return [] }

        let qChars = Array(q)

        // 优先整段连续匹配（前缀 / 子串）。
        if qChars.count <= loweredChars.count {
            let lastStart = loweredChars.count - qChars.count
            for start in 0...lastStart {
                var matched = true
                for offset in 0..<qChars.count where loweredChars[start + offset] != qChars[offset] {
                    matched = false
                    break
                }
                if matched {
                    return Array(start..<(start + qChars.count))
                }
            }
        }

        // 退化为有序子序列。
        var indices: [Int] = []
        var qi = 0
        for (i, ch) in loweredChars.enumerated() {
            guard qi < qChars.count else { break }
            if ch == qChars[qi] {
                indices.append(i)
                qi += 1
            }
        }
        return qi == qChars.count ? indices : []
    }
}
