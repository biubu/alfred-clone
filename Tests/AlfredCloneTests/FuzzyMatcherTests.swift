import Testing
@testable import AlfredClone

@Suite("FuzzyMatcher")
struct FuzzyMatcherTests {
    @Test func emptyQueryMatchesEverything() {
        #expect(FuzzyMatcher.score(query: "", candidate: "Safari") == 0)
    }

    @Test func exactPrefixAndWordPrefix() {
        #expect(FuzzyMatcher.score(query: "Safari", candidate: "Safari") == 5000)
        #expect(FuzzyMatcher.score(query: "saf", candidate: "Safari") == 4000 - 3)
        // 词首匹配："ph" -> "Adobe Photoshop"
        let score = FuzzyMatcher.score(query: "ph", candidate: "Adobe Photoshop") ?? 0
        #expect(score < 4000)
        #expect(score >= 3000)
    }

    @Test func acronymMatch() {
        #expect(FuzzyMatcher.score(query: "as", candidate: "App Store") == 3000)
    }

    @Test func subsequenceMatchAndNoMatch() {
        #expect(FuzzyMatcher.score(query: "clc", candidate: "Calculator") != nil)
        #expect(FuzzyMatcher.score(query: "xyz", candidate: "Finder") == nil)
    }

    @Test func preparedCandidateMatchesLegacyScoring() {
        let candidates = ["Safari", "System Settings", "Calculator", "Adobe Photoshop 2024", "活动监视器"]
        let queries = ["sa", "st", "cal", "ps", "calc", "活", "xyz"]
        for candidate in candidates {
            let prepared = FuzzyMatcher.prepare(candidate)
            for query in queries {
                #expect(FuzzyMatcher.score(query: query, candidate: candidate)
                        == FuzzyMatcher.score(query: query, prepared: prepared),
                        "mismatch for \(query) -> \(candidate)")
            }
        }
    }

    @Test func normalizedQueryReuse() {
        let q = FuzzyMatcher.normalizedQuery("  CAL ")
        #expect(q == "cal")
        let prepared = FuzzyMatcher.prepare("Calculator")
        #expect(FuzzyMatcher.score(normalizedQuery: q, prepared: prepared) == 3993)
    }

    @Test func highlightIndicesContiguous() {
        #expect(FuzzyMatcher.highlightIndices(query: "saf", candidate: "Safari") == [0, 1, 2])
        #expect(FuzzyMatcher.highlightIndices(query: "fari", candidate: "Safari") == [2, 3, 4, 5])
    }

    @Test func highlightIndicesSubsequence() {
        #expect(FuzzyMatcher.highlightIndices(query: "clc", candidate: "Calculator") == [0, 2, 3])
    }

    @Test func highlightIndicesNoMatchOrEmpty() {
        #expect(FuzzyMatcher.highlightIndices(query: "", candidate: "Safari") == [])
        #expect(FuzzyMatcher.highlightIndices(query: "zzz", candidate: "Safari") == [])
    }

    @Test func highlightIndicesChinese() {
        #expect(FuzzyMatcher.highlightIndices(query: "剪贴", candidate: "剪贴板历史") == [0, 1])
    }
}
