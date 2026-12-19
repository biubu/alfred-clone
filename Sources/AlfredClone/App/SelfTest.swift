import AppKit
import Foundation

enum SelfTest {
    static func run() {
        print("== Alfred Clone Self Test ==")

        let calcCases: [(String, String)] = [
            ("2+3*4", "14"),
            ("sqrt(16)", "4"),
            ("2^10", "1024"),
            ("(1+2)/3", "1"),
            ("10%", "0.1"),
            ("sin(0)", "0")
        ]
        for (expr, expected) in calcCases {
            let value = Calculator.evaluateIfExpression(expr)
            let formatted = value.map { Calculator.format($0) } ?? "nil"
            print("calc \(expr) = \(formatted) (expected \(expected))")
        }

        let fuzzyCases: [(String, String)] = [
            ("cal", "Calculator"),
            ("st", "System Settings"),
            ("saf", "Safari"),
            ("xyz", "Finder")
        ]
        for (query, candidate) in fuzzyCases {
            let score = FuzzyMatcher.score(query: query, candidate: candidate)
            print("fuzzy \(query) -> \(candidate): \(score.map(String.init) ?? "nil")")
        }

        let apps = AppIndex.scanApplications()
        print("apps indexed: \(apps.count)")
        for app in apps.prefix(10) {
            print("  app: \(app.name) — \(app.path)")
        }

        let matches = apps.compactMap { app -> (String, Int)? in
            guard let score = FuzzyMatcher.score(query: "cal", candidate: app.name) else { return nil }
            return (app.name, score)
        }
        .sorted { $0.1 > $1.1 }
        .prefix(6)
        print("top matches for 'cal':")
        for match in matches {
            print("  \(match.0) [\(match.1)]")
        }

        print("clipboard items: \(ClipboardStore.shared.items.count)")
        print("== Self Test Finished ==")
        exit(0)
    }
}
