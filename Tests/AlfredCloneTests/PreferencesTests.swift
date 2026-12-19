import Carbon.HIToolbox
import Foundation
import Testing
@testable import AlfredClone

@Suite("Preferences")
struct PreferencesTests {
    @Test func emptyJSONFallsBackToDefaults() throws {
        let prefs = try JSONDecoder().decode(AppPreferences.self, from: Data("{}".utf8))
        #expect(prefs.hotkey == HotKeyConfig())
        #expect(prefs.theme == ThemeConfig())
        #expect(prefs.search == SearchConfig())
        #expect(prefs.clipboard == ClipboardConfig())
        #expect(prefs.workflows.count == Workflow.defaults.count)
        #expect(!prefs.launchAtLogin)
        // 自定义 decoder 对缺失的 firstLaunch 使用默认 false
        #expect(!prefs.firstLaunch)
    }

    @Test func roundTrip() throws {
        var prefs = AppPreferences()
        prefs.theme.accentHex = "#A46BFF"
        prefs.theme.fontSize = 16
        prefs.search.maxResults = 40
        prefs.search.fileSearchEnabled = false
        prefs.clipboard.maxItems = 200
        prefs.workflows = [Workflow(keyword: "kw", title: "标题", subtitle: "副标题",
                                    type: .script, payload: "echo $WF_ARG", icon: "terminal",
                                    captureOutput: true)]

        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: data)
        #expect(decoded == prefs)
    }

    @Test func hotKeyDisplayString() {
        var config = HotKeyConfig(keyCode: 49, modifiers: UInt32(optionKey), enabled: true)
        #expect(config.displayString == "⌥空格")
        config.enabled = false
        #expect(config.displayString == "未启用")
    }

    @Test func defaultWorkflowsAreUsable() {
        let keywords = Workflow.defaults.map(\.keyword)
        #expect(Set(keywords).count == keywords.count, "默认工作流关键字不应重复")
        #expect(Workflow.defaults.allSatisfy { !$0.payload.isEmpty && !$0.title.isEmpty })
    }
}
