import AppKit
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

    var previewTitle: String {
        switch kind {
        case .text:
            let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? "（空文本）" : t.replacingOccurrences(of: "\n", with: " ")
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
            add(ClipboardItem(kind: .text, text: text, filePath: nil, date: Date(), appName: sourceName))
            return
        }

        if let png = pngData(from: pb) {
            let name = UUID().uuidString + ".png"
            let url = AppPaths.clipboardImages.appendingPathComponent(name)
            do {
                try png.write(to: url)
                add(ClipboardItem(kind: .image, text: nil, filePath: url.path, date: Date(), appName: sourceName))
            } catch {
                NSLog("AlfredClone: failed to save clipboard image: \(error)")
            }
            return
        }

        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            let text = urls.map(\.path).joined(separator: "\n")
            add(ClipboardItem(kind: .files, text: text, filePath: nil, date: Date(), appName: sourceName))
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
        if let existing = items.first(where: { $0.sameContent(as: item) }) {
            items.removeAll { $0.id == existing.id }
        }
        items.insert(item, at: 0)
        trimIfNeeded()
        saveSoon()
    }

    private func trimIfNeeded() {
        guard items.count > maxItems else { return }
        let removed = Array(items[maxItems...])
        items.removeSubrange(maxItems...)
        for item in removed { deleteImageFile(item) }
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

    private func saveSoon() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            guard let data = try? encoder.encode(self.items) else { return }
            try? data.write(to: Self.fileURL, options: .atomic)
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    func flush() {
        saveWork?.cancel()
        saveWork = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(items) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }
}
