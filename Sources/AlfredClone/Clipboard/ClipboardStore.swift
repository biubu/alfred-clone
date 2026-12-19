import AppKit
import CryptoKit
import Foundation
import SwiftUI

enum ClipboardKind: String, Codable {
    case text
    case image
    case files

    var label: String {
        switch self {
        case .text: return "文本"
        case .image: return "图片"
        case .files: return "文件"
        }
    }
}

struct ClipboardItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: ClipboardKind
    var text: String?
    var filePath: String?
    var date: Date
    var appName: String?
    /// 图片内容的 SHA-256，用于去重（文件路径每次都是新的 UUID，不能作为判据）。
    var contentHash: String? = nil
    /// 预先小写化的检索前缀，避免过滤时对每条 200KB 文本反复 lowercased()。
    var searchText: String? = nil
    /// 置顶/收藏；使用可选类型以兼容旧版本 JSON（缺少该字段时视为未置顶）。
    var pinned: Bool? = nil

    var isPinned: Bool { pinned == true }

    /// 在入库时调用，构造用于快速过滤的检索文本。
    mutating func buildSearchText() {
        var parts = [previewTitle]
        if let appName, !appName.isEmpty { parts.append(appName) }
        if let text { parts.append(String(text.prefix(2000))) }
        searchText = parts.joined(separator: "\n").lowercased()
    }

    var previewTitle: String {
        switch kind {
        case .text:
            let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { return "（空文本）" }
            let singleLine = t.replacingOccurrences(of: "\n", with: " ")
            // 长文本只在列表里展示开头，避免整段 200KB 文本参与每帧的布局与字符串比较。
            return singleLine.count > 200 ? String(singleLine.prefix(200)) + "…" : singleLine
        case .image:
            return "[图片] \(appName ?? "剪贴板")"
        case .files:
            let first = (text ?? "").split(separator: "\n").first.map(String.init) ?? ""
            return "[文件] \((first as NSString).lastPathComponent)"
        }
    }

    var previewSubtitle: String {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm"
        var parts = [df.string(from: date)]
        if let appName, !appName.isEmpty, kind != .image { parts.append(appName) }
        if kind == .text, let text {
            parts.append("\(text.count) 字符")
        }
        if kind == .files, let text {
            parts.append("\(text.split(separator: "\n").count) 个项目")
        }
        return parts.joined(separator: " · ")
    }

    func sameContent(as other: ClipboardItem) -> Bool {
        kind == other.kind && text == other.text && filePath == other.filePath
    }
}

final class ClipboardStore: ObservableObject {
    static let shared = ClipboardStore()

    @Published private(set) var items: [ClipboardItem] = []

    private var timer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var maxItems = 120
    private var saveWork: DispatchWorkItem?

    private static var fileURL: URL {
        AppPaths.applicationSupport.appendingPathComponent("clipboard.json")
    }

    private init() {
        load()
        // 旧版本写出的文件是默认 0644，启动时顺手收紧一次。
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: Self.fileURL.path)
    }

    // MARK: Monitoring

    func setMonitoring(_ enabled: Bool) {
        timer?.invalidate()
        timer = nil
        guard enabled else { return }
        lastChangeCount = NSPasteboard.general.changeCount
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.poll()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func applyLimit() {
        maxItems = max(10, PreferencesStore.shared.prefs.clipboard.maxItems)
        trimIfNeeded()
        saveSoon()
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        guard pb.changeCount != 0 else { return }

        let frontApp = NSWorkspace.shared.frontmostApplication?.localizedName
        let sourceName: String? = (frontApp == "AlfredClone" || frontApp == "Alfred Clone") ? nil : frontApp

        if let string = pb.string(forType: .string), !string.isEmpty {
            let text = String(string.prefix(200_000))
            var item = ClipboardItem(kind: .text, text: text, filePath: nil, date: Date(), appName: sourceName)
            item.buildSearchText()
            add(item)
            return
        }

        if let png = pngData(from: pb) {
            let hash = Self.sha256(png)
            // 同一张图反复复制时直接置顶，不再生成新文件。
            if let existing = items.first(where: { $0.kind == .image && $0.contentHash == hash }) {
                promote(existing)
                return
            }
            let name = UUID().uuidString + ".png"
            let url = AppPaths.clipboardImages.appendingPathComponent(name)
            do {
                try png.write(to: url)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                                       ofItemAtPath: url.path)
                var item = ClipboardItem(kind: .image, text: nil, filePath: url.path, date: Date(), appName: sourceName)
                item.contentHash = hash
                item.buildSearchText()
                add(item)
            } catch {
                NSLog("AlfredClone: failed to save clipboard image: \(error)")
            }
            return
        }

        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            let text = urls.map(\.path).joined(separator: "\n")
            var item = ClipboardItem(kind: .files, text: text, filePath: nil, date: Date(), appName: sourceName)
            item.buildSearchText()
            add(item)
        }
    }

    private func pngData(from pb: NSPasteboard) -> Data? {
        if let data = pb.data(forType: .png) { return data }
        guard let tiff = pb.data(forType: .tiff) else { return nil }
        guard let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    // MARK: Mutations

    private func add(_ item: ClipboardItem) {
        var item = item
        if item.searchText == nil { item.buildSearchText() }

        let duplicate = items.first { existing in
            if item.kind == .image, let hash = item.contentHash {
                return existing.kind == .image && existing.contentHash == hash
            }
            return existing.sameContent(as: item)
        }
        if let duplicate {
            // 重复复制已置顶的内容时保留置顶状态。
            if duplicate.isPinned { item.pinned = true }
            items.removeAll { $0.id == duplicate.id }
            deleteImageFile(duplicate)
        }

        items.insert(item, at: 0)
        trimIfNeeded()
        saveSoon()
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func trimIfNeeded() {
        guard items.count > maxItems else { return }
        // 置顶项永不自动清理；未置顶项共享剩余名额。
        let pinnedCount = items.filter(\.isPinned).count
        let unpinnedBudget = max(0, maxItems - pinnedCount)
        var kept: [ClipboardItem] = []
        var removed: [ClipboardItem] = []
        var unpinnedKept = 0
        for item in items {
            if item.isPinned {
                kept.append(item)
            } else if unpinnedKept < unpinnedBudget {
                kept.append(item)
                unpinnedKept += 1
            } else {
                removed.append(item)
            }
        }
        items = kept
        for item in removed { deleteImageFile(item) }
    }

    /// 置顶 / 取消置顶单条记录。
    func setPinned(_ item: ClipboardItem, _ pinned: Bool) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].pinned = pinned
        trimIfNeeded()
        saveSoon()
    }

    func copyToPasteboard(_ item: ClipboardItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .text, .files:
            pb.setString(item.text ?? "", forType: .string)
        case .image:
            if let path = item.filePath, let image = NSImage(contentsOfFile: path) {
                pb.writeObjects([image])
            }
        }
        lastChangeCount = pb.changeCount
        promote(item)
    }

    private func promote(_ item: ClipboardItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }), idx != 0 else { return }
        var copy = items.remove(at: idx)
        copy.date = Date()
        items.insert(copy, at: 0)
        saveSoon()
    }

    func delete(_ item: ClipboardItem) {
        items.removeAll { $0.id == item.id }
        deleteImageFile(item)
        saveSoon()
    }

    func clear() {
        for item in items { deleteImageFile(item) }
        items.removeAll()
        saveSoon()
    }

    private func deleteImageFile(_ item: ClipboardItem) {
        guard item.kind == .image, let path = item.filePath else { return }
        try? FileManager.default.removeItem(atPath: path)
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: Self.fileURL) else { return }
        guard let decoded = try? JSONDecoder().decode([ClipboardItem].self, from: data) else { return }
        items = decoded.filter { item in
            item.kind != .image || (item.filePath.map { FileManager.default.fileExists(atPath: $0) } ?? false)
        }
    }

    /// 编码最多 120 条、每条可达 200KB 的文本，必须离开主线程，否则复制大段内容会卡 UI。
    private static let writeQueue = DispatchQueue(label: "com.alfredclone.clipboard.write",
                                                  qos: .utility)

    private func saveSoon() {
        saveWork?.cancel()
        let snapshot = items
        let work = DispatchWorkItem {
            Self.writeQueue.async { Self.persist(snapshot) }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private static func persist(_ items: [ClipboardItem]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(items) else { return }
        try? data.write(to: fileURL, options: .atomic)
        // 剪贴板可能包含密码等敏感内容，收紧到仅当前用户可读。
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: fileURL.path)
    }

    func flush() {
        saveWork?.cancel()
        saveWork = nil
        let snapshot = items
        Self.writeQueue.sync { Self.persist(snapshot) }
    }
}
