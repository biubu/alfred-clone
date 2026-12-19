import AppKit
import Carbon.HIToolbox
import Foundation

// MARK: - Hotkey

struct HotKeyConfig: Codable, Equatable {
    var keyCode: UInt32 = UInt32(kVK_Space)
    var modifiers: UInt32 = UInt32(optionKey)
    var enabled: Bool = true

    var displayString: String {
        guard enabled else { return "未启用" }
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + HotKeyConfig.keyName(for: keyCode)
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }

    static func hasStrongModifier(_ modifiers: UInt32) -> Bool {
        modifiers & UInt32(cmdKey) != 0
            || modifiers & UInt32(optionKey) != 0
            || modifiers & UInt32(controlKey) != 0
    }

    static func keyName(for code: UInt32) -> String {
        let map: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩",
            37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
            44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "空格",
            50: "`", 51: "⌫", 53: "⎋", 96: "F5", 97: "F6", 98: "F7",
            99: "F3", 100: "F8", 101: "F9", 103: "F11", 105: "F13",
            107: "F14", 109: "F10", 111: "F12", 113: "F15",
            115: "Home", 116: "Page Up", 117: "Forward Delete", 118: "F4",
            119: "End", 120: "F2", 121: "Page Down", 122: "F1",
            123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        return map[code] ?? "键\(code)"
    }
}

// MARK: - Settings models

struct ThemeConfig: Codable, Equatable {
    var accentHex: String = "#4C8DFF"
    var backgroundOpacity: Double = 0.84
    var fontSize: Double = 14
    var showSubtitles: Bool = true
    var showKindBadge: Bool = true
}

struct SearchConfig: Codable, Equatable {
    var fileSearchEnabled: Bool = true
    var webSearchEnabled: Bool = true
    var maxResults: Int = 26
    var fileResultLimit: Int = 10
}

struct ClipboardConfig: Codable, Equatable {
    var enabled: Bool = true
    var maxItems: Int = 120
}

struct AppPreferences: Codable, Equatable {
    var hotkey = HotKeyConfig()
    var theme = ThemeConfig()
    var search = SearchConfig()
    var clipboard = ClipboardConfig()
    var workflows: [Workflow] = Workflow.defaults
    var launchAtLogin = false
    var firstLaunch = true

    init() {}

    enum CodingKeys: String, CodingKey {
        case hotkey, theme, search, clipboard, workflows, launchAtLogin, firstLaunch
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hotkey = try c.decodeIfPresent(HotKeyConfig.self, forKey: .hotkey) ?? HotKeyConfig()
        theme = try c.decodeIfPresent(ThemeConfig.self, forKey: .theme) ?? ThemeConfig()
        search = try c.decodeIfPresent(SearchConfig.self, forKey: .search) ?? SearchConfig()
        clipboard = try c.decodeIfPresent(ClipboardConfig.self, forKey: .clipboard) ?? ClipboardConfig()
        workflows = try c.decodeIfPresent([Workflow].self, forKey: .workflows) ?? Workflow.defaults
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        firstLaunch = try c.decodeIfPresent(Bool.self, forKey: .firstLaunch) ?? false
    }
}

// MARK: - Store

final class PreferencesStore: ObservableObject {
    static let shared = PreferencesStore()

    @Published var prefs: AppPreferences {
        didSet {
            if prefs.hotkey != oldValue.hotkey {
                _ = HotKeyManager.shared.register(prefs.hotkey)
            }
            if prefs.clipboard.enabled != oldValue.clipboard.enabled {
                ClipboardStore.shared.setMonitoring(prefs.clipboard.enabled)
            }
            if prefs.clipboard.maxItems != oldValue.clipboard.maxItems {
                ClipboardStore.shared.applyLimit()
            }
            if prefs.workflows != oldValue.workflows {
                NotificationCenter.default.post(name: .workflowsChanged, object: nil)
            }
            scheduleSave()
        }
    }

    private var saveWork: DispatchWorkItem?

    private static var fileURL: URL {
        AppPaths.applicationSupport.appendingPathComponent("preferences.json")
    }

    private static let writeQueue = DispatchQueue(label: "com.alfredclone.preferences.write",
                                                  qos: .utility)

    private init() {
        prefs = Self.load()
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: Self.fileURL.path)
    }

    private static func load() -> AppPreferences {
        guard let data = try? Data(contentsOf: fileURL) else { return AppPreferences() }
        do {
            return try JSONDecoder().decode(AppPreferences.self, from: data)
        } catch {
            NSLog("AlfredClone: failed to load preferences: \(error)")
            return AppPreferences()
        }
    }

    /// 拖拽 Slider 等连续修改会高频触发 didSet，这里合并写盘，避免每次 tick 都同步写文件。
    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = prefs
        let work = DispatchWorkItem {
            Self.writeQueue.async { Self.persist(snapshot) }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    func save() {
        saveWork?.cancel()
        saveWork = nil
        Self.persist(prefs)
    }

    private static func persist(_ prefs: AppPreferences) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(prefs) else { return }
        try? data.write(to: fileURL, options: .atomic)
        // 工作流里可能包含脚本/令牌，收紧权限。
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: fileURL.path)
    }

    func reset() {
        prefs = AppPreferences()
    }
}

extension Notification.Name {
    static let workflowsChanged = Notification.Name("AlfredClone.workflowsChanged")
}
