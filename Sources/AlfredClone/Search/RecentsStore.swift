import Foundation

struct AppUsage: Codable {
    var count: Int
    var lastUsed: Date
}

final class RecentsStore: ObservableObject {
    static let shared = RecentsStore()

    @Published private(set) var usage: [String: AppUsage] = [:]

    private var saveWork: DispatchWorkItem?
    private static var fileURL: URL {
        AppPaths.applicationSupport.appendingPathComponent("recents.json")
    }

    private init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let decoded = try? JSONDecoder().decode([String: AppUsage].self, from: data) {
            usage = decoded
        }
    }

    func record(_ path: String) {
        var entry = usage[path] ?? AppUsage(count: 0, lastUsed: Date.distantPast)
        entry.count += 1
        entry.lastUsed = Date()
        usage[path] = entry
        scheduleSave()
    }

    func score(for path: String) -> Double {
        guard let entry = usage[path] else { return 0 }
        let recency: Double
        let days = Date().timeIntervalSince(entry.lastUsed) / 86400
        if days < 1 { recency = 60 }
        else if days < 7 { recency = 40 - days * 4 }
        else if days < 30 { recency = 12 - days * 0.2 }
        else { recency = 0 }
        return min(Double(entry.count) * 8, 80) + max(recency, 0)
    }

    func topPaths(limit: Int) -> [String] {
        usage.sorted { lhs, rhs in
            let ls = score(for: lhs.key)
            let rs = score(for: rhs.key)
            return ls > rs
        }
        .prefix(limit)
        .map(\.key)
    }

    func reset() {
        usage = [:]
        scheduleSave()
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            if let data = try? encoder.encode(self.usage) {
                try? data.write(to: Self.fileURL, options: .atomic)
            }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }
}
