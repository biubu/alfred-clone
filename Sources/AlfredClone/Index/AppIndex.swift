import AppKit
import Foundation

struct AppEntry: Identifiable, Hashable {
    let path: String
    let name: String
    let bundleID: String?

    /// 扫描时一次性算好，避免每次按键对每个应用重复分词。
    let preparedName: FuzzyMatcher.Prepared
    let preparedBundleID: FuzzyMatcher.Prepared?

    var id: String { path }

    init(path: String, name: String, bundleID: String?) {
        self.path = path
        self.name = name
        self.bundleID = bundleID
        preparedName = FuzzyMatcher.prepare(name)
        preparedBundleID = bundleID.map(FuzzyMatcher.prepare)
    }
}

final class AppIndex: ObservableObject {
    static let shared = AppIndex()

    @Published private(set) var apps: [AppEntry] = []
    @Published private(set) var isLoading = false

    private var scanToken = 0

    private init() {}

    func load() {
        guard !isLoading else { return }
        isLoading = true
        scanToken &+= 1
        let token = scanToken
        DispatchQueue.global(qos: .userInitiated).async {
            let scanned = AppIndex.scanApplications()
            DispatchQueue.main.async {
                // 已有更新的扫描（reload）启动时，丢弃这次过期结果。
                guard token == self.scanToken else { return }
                self.apps = scanned
                self.isLoading = false
            }
        }
    }

    func reload() {
        // 让正在进行的扫描失效，避免两次扫描并发完成后互相覆盖。
        scanToken &+= 1
        isLoading = false
        load()
    }

    nonisolated static func scanApplications() -> [AppEntry] {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        let roots = ["/Applications",
                     "/System/Applications",
                     "/Applications/Utilities",
                     "/System/Applications/Utilities",
                     home + "/Applications"]

        var seenPaths = Set<String>()
        var seenIDs = Set<String>()
        var result: [AppEntry] = []

        for root in roots {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: root, isDirectory: &isDir), isDir.boolValue else { continue }
            guard let enumerator = fm.enumerator(at: URL(fileURLWithPath: root),
                                                 includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                 options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }

            while let url = enumerator.nextObject() as? URL {
                if enumerator.level >= 4 {
                    enumerator.skipDescendants()
                    continue
                }
                guard url.pathExtension.lowercased() == "app" else { continue }
                let path = url.standardizedFileURL.path
                guard !seenPaths.contains(path) else { continue }

                let infoURL = url.appendingPathComponent("Contents/Info.plist")
                var name = url.deletingPathExtension().lastPathComponent
                var bundleID: String?

                if let data = try? Data(contentsOf: infoURL),
                   let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
                    if let type = plist["CFBundlePackageType"] as? String, type != "APPL" {
                        continue
                    }
                    if let display = plist["CFBundleDisplayName"] as? String, !display.isEmpty {
                        name = display
                    } else if let bundleName = plist["CFBundleName"] as? String, !bundleName.isEmpty {
                        name = bundleName
                    }
                    bundleID = plist["CFBundleIdentifier"] as? String
                    if let id = bundleID, id.hasPrefix("com.alfredclone") {
                        continue
                    }
                }

                guard !name.isEmpty else { continue }
                if let id = bundleID {
                    if seenIDs.contains(id) { continue }
                    seenIDs.insert(id)
                }
                seenPaths.insert(path)
                result.append(AppEntry(path: path, name: name, bundleID: bundleID))
            }
        }

        let finderPath = "/System/Library/CoreServices/Finder.app"
        if fm.fileExists(atPath: finderPath), !seenPaths.contains(finderPath) {
            result.append(AppEntry(path: finderPath, name: "Finder", bundleID: "com.apple.finder"))
        }

        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}