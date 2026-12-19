import ServiceManagement
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case appearance
    case search
    case clipboard
    case workflows
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "通用"
        case .appearance: return "外观"
        case .search: return "搜索"
        case .clipboard: return "剪贴板"
        case .workflows: return "工作流"
        case .about: return "关于"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintpalette"
        case .search: return "magnifyingglass"
        case .clipboard: return "doc.on.clipboard"
        case .workflows: return "bolt"
        case .about: return "info.circle"
        }
    }
}

struct SettingsView: View {
    @ObservedObject private var store = PreferencesStore.shared
    @ObservedObject private var hotKeyManager = HotKeyManager.shared
    @ObservedObject private var clipboard = ClipboardStore.shared
    @ObservedObject private var appIndex = AppIndex.shared
    @ObservedObject private var recents = RecentsStore.shared

    @State private var section: SettingsSection = .general
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var editingWorkflow: Workflow?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detail
        }
        .frame(minWidth: 720, minHeight: 500)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(item: $editingWorkflow) { workflow in
            WorkflowEditorSheet(workflow: workflow,
                                onSave: { saved in
                                    saveWorkflow(saved)
                                    editingWorkflow = nil
                                },
                                onCancel: { editingWorkflow = nil })
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(SettingsSection.allCases) { item in
                Button {
                    section = item
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 16)
                        Text(item.title)
                            .font(.system(size: 12.5))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 30)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(section == item ? Color.accentColor.opacity(0.16) : Color.clear)
                    )
                    .foregroundColor(section == item ? .accentColor : .primary.opacity(0.8))
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Text("Alfred Clone \(AppInfo.shortVersion)")
                .font(.system(size: 10))
                .foregroundColor(.secondary.opacity(0.7))
                .padding(.horizontal, 9)
        }
        .padding(12)
        .frame(width: 188)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    // MARK: Detail

    private var detail: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 16) {
                Text(section.title)
                    .font(.system(size: 22, weight: .bold))
                sectionContent
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch section {
        case .general: generalSection
        case .appearance: appearanceSection
        case .search: searchSection
        case .clipboard: clipboardSection
        case .workflows: workflowsSection
        case .about: aboutSection
        }
    }

    // MARK: General

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            card("呼出快捷键", subtitle: "全局生效，在任意应用中按下即可呼出启动器") {
                HotKeyRecorderView(config: store.prefs.hotkey) { newConfig in
                    store.prefs.hotkey = newConfig
                }

                HStack {
                    Toggle("启用全局快捷键", isOn: $store.prefs.hotkey.enabled)
                        .toggleStyle(.switch)
                    Spacer()
                    if let error = hotKeyManager.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.orange)
                    } else if hotKeyManager.isRegistered {
                        Label("已生效", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.green)
                    }
                }
            }

            card("启动", subtitle: "登录 macOS 后自动在菜单栏运行") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("登录时自动启动")
                            .font(.system(size: 12.5))
                        Text("需要将 AlfredClone.app 放入 /Applications 后生效")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(get: { launchAtLogin }, set: updateLaunchAtLogin))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                if let loginError {
                    Text(loginError)
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                }
            }

            card("重置", subtitle: "恢复快捷键、外观、搜索、剪贴板与工作流的默认设置") {
                HStack {
                    Spacer()
                    Button("恢复默认设置") {
                        NSApp.activate(ignoringOtherApps: true)
                        if FileActions.confirm("恢复默认设置？", "当前的所有自定义设置将被覆盖。") {
                            store.reset()
                        }
                    }
                    .foregroundColor(.red)
                }
            }

            card("提示") {
                Text("文件搜索依赖 Spotlight 索引，范围为你的用户目录。首次搜索可能需要几秒。执行 AppleScript 或系统控制命令时，macOS 可能请求自动化权限。")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = enabled
            loginError = nil
            store.prefs.launchAtLogin = enabled
        } catch {
            loginError = "无法更新登录项：\(error.localizedDescription)"
        }
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            card("强调色", subtitle: "用于选中行、图标与高亮") {
                HStack(spacing: 12) {
                    ForEach(AccentPreset.allCases) { preset in
                        Button {
                            store.prefs.theme.accentHex = preset.rawValue
                        } label: {
                            Circle()
                                .fill(preset.color)
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Circle().strokeBorder(
                                        Color.white.opacity(store.prefs.theme.accentHex == preset.rawValue ? 0.95 : 0),
                                        lineWidth: 2
                                    )
                                )
                                .overlay(
                                    Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(preset.name)
                    }
                    Spacer()
                }
            }

            card("背景", subtitle: "调整毛玻璃背景的明暗程度") {
                HStack(spacing: 12) {
                    Image(systemName: "sun.max")
                        .foregroundColor(.secondary)
                    Slider(value: $store.prefs.theme.backgroundOpacity, in: 0.35...1.0)
                    Image(systemName: "moon.fill")
                        .foregroundColor(.secondary)
                    Text("\(Int(store.prefs.theme.backgroundOpacity * 100))%")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .frame(width: 38, alignment: .trailing)
                }
            }

            card("文字与布局", subtitle: "调整结果列表的显示密度") {
                HStack {
                    Text("字号")
                        .font(.system(size: 12.5))
                    Slider(value: $store.prefs.theme.fontSize, in: 12...18, step: 1)
                    Text("\(Int(store.prefs.theme.fontSize)) pt")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .frame(width: 38, alignment: .trailing)
                }

                Toggle("显示副标题（路径、说明等信息）", isOn: $store.prefs.theme.showSubtitles)
                    .toggleStyle(.switch)
                Toggle("显示结果类型标签（应用、文件、工作流…）", isOn: $store.prefs.theme.showKindBadge)
                    .toggleStyle(.switch)
            }
        }
    }

    // MARK: Search

    private var searchSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            card("搜索范围", subtitle: "应用来自本地扫描，文件来自 Spotlight 索引") {
                Toggle("搜索文件（mdfind / Spotlight）", isOn: $store.prefs.search.fileSearchEnabled)
                    .toggleStyle(.switch)
                Toggle("无匹配结果时显示网页搜索", isOn: $store.prefs.search.webSearchEnabled)
                    .toggleStyle(.switch)
            }

            card("结果数量") {
                Stepper("最多显示 \(store.prefs.search.maxResults) 条结果",
                        value: $store.prefs.search.maxResults, in: 10...60)
                Stepper("最多显示 \(store.prefs.search.fileResultLimit) 条文件结果",
                        value: $store.prefs.search.fileResultLimit, in: 3...20)
            }

            card("最近使用", subtitle: "启动器会记住你打开的应用，用于排序空查询时的结果") {
                HStack {
                    Text("已记录 \(recents.usage.count) 个应用")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("清除最近使用记录") {
                        RecentsStore.shared.reset()
                    }
                }
            }

            card("索引") {
                HStack {
                    Text("已索引 \(appIndex.apps.count) 个应用")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("重新扫描") {
                        AppIndex.shared.reload()
                    }
                }
            }
        }
    }

    // MARK: Clipboard

    private var clipboardSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            card("剪贴板历史", subtitle: "后台记录复制的文本、图片与文件") {
                Toggle("启用剪贴板历史", isOn: $store.prefs.clipboard.enabled)
                    .toggleStyle(.switch)
                Stepper("最多保留 \(store.prefs.clipboard.maxItems) 条记录",
                        value: $store.prefs.clipboard.maxItems, in: 20...500, step: 10)
            }

            card("使用方式") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("在启动器输入 clip 或 cb 打开历史，输入 clip 关键词 可过滤。")
                    Text("选中记录按 ⏎ 复制到系统剪贴板，然后按 ⌘V 粘贴。")
                    Text("按 ⇥ 展开动作面板可置顶记录；置顶项始终排在前面，且不会被自动清理。")
                    Text("图片以 PNG 形式保存在 Application Support 目录，删除记录时会一并清理。")
                }
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            card("清理") {
                HStack {
                    Text("当前 \(clipboard.items.count) 条记录")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("清空剪贴板历史") {
                        NSApp.activate(ignoringOtherApps: true)
                        if FileActions.confirm("清空剪贴板历史？", "所有记录（包括图片文件）将被删除。") {
                            clipboard.clear()
                        }
                    }
                    .foregroundColor(.red)
                }
            }
        }
    }

    // MARK: Workflows

    private var workflowsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            card("工作流", subtitle: "输入关键字触发网址、Shell 脚本或 AppleScript。在关键字后加空格可传入参数（{query}）。") {
                HStack {
                    Button {
                        editingWorkflow = Workflow()
                    } label: {
                        Label("添加工作流", systemImage: "plus")
                    }
                    Spacer()
                    Button("恢复默认工作流") {
                        NSApp.activate(ignoringOtherApps: true)
                        if FileActions.confirm("恢复默认工作流？", "自定义工作流将被覆盖。") {
                            store.prefs.workflows = Workflow.defaults
                        }
                    }
                }
            }

            if store.prefs.workflows.isEmpty {
                Text("还没有工作流，点击上方按钮添加一个。")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 30)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(store.prefs.workflows.enumerated()), id: \.element.id) { index, workflow in
                        workflowRow(workflow)
                        if index < store.prefs.workflows.count - 1 {
                            Divider().padding(.leading, 44)
                        }
                    }
                }
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
        }
    }

    private func workflowRow(_ workflow: Workflow) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
                Image(systemName: workflow.icon)
                    .font(.system(size: 13))
                    .foregroundColor(.accentColor)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(workflow.title.isEmpty ? "未命名工作流" : workflow.title)
                        .font(.system(size: 12.5, weight: .medium))
                    Text(workflow.keyword)
                        .font(.system(size: 10, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
                Text("\(workflow.type.label) · \(workflow.subtitle)")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                editingWorkflow = workflow
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .help("编辑")

            Button {
                store.prefs.workflows.removeAll { $0.id == workflow.id }
            } label: {
                Image(systemName: "trash")
                    .foregroundColor(.red.opacity(0.8))
            }
            .buttonStyle(.borderless)
            .help("删除")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func saveWorkflow(_ workflow: Workflow) {
        if let index = store.prefs.workflows.firstIndex(where: { $0.id == workflow.id }) {
            store.prefs.workflows[index] = workflow
        } else {
            store.prefs.workflows.append(workflow)
        }
    }

    // MARK: About

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(colors: [Color(hex: "#4C8DFF"), Color(hex: "#8A5CFF")],
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing)
                        )
                    Text("A")
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                .frame(width: 78, height: 78)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Alfred Clone")
                        .font(.system(size: 22, weight: .bold))
                    Text("版本 \(AppInfo.version) · SwiftUI 原生 macOS 启动器")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Text("灵感来自 Alfred，独立实现。")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                Spacer()
            }

            card("快捷键") {
                VStack(spacing: 8) {
                    shortcutRow("⌥ 空格", "呼出 / 隐藏启动器")
                    shortcutRow("↑ ↓", "选择结果")
                    shortcutRow("⏎", "执行主操作")
                    shortcutRow("⇥", "展开动作面板")
                    shortcutRow("⌘ 1–9", "执行对应的快捷动作")
                    shortcutRow("⌘ Y", "Quick Look 预览选中的文件或图片")
                    shortcutRow("⎋", "清空搜索 / 关闭面板")
                    shortcutRow("⌘ ,", "打开偏好设置")
                }
            }

            card("功能") {
                VStack(alignment: .leading, spacing: 6) {
                    bullet("模糊搜索应用、文件与系统命令")
                    bullet("计算器：直接输入 2+3*4 或 sqrt(2)")
                    bullet("剪贴板历史：文本、图片与文件")
                    bullet("工作流：网址、Shell 脚本与 AppleScript")
                    bullet("动作面板：在 Finder 显示、复制路径、终端中打开、移到废纸篓")
                    bullet("可自定义全局快捷键、强调色、字号与背景")
                }
            }

            Text("所有数据保存在 ~/Library/Application Support/AlfredClone")
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
                .textSelection(.enabled)
        }
    }

    private func shortcutRow(_ keys: String, _ desc: String) -> some View {
        HStack {
            Text(keys)
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.07)))
            Text(desc)
                .font(.system(size: 12))
            Spacer()
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text("•").foregroundColor(.accentColor)
            Text(text).font(.system(size: 12))
        }
    }

    // MARK: Helpers

    private func card<Content: View>(_ title: String,
                                     subtitle: String? = nil,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}
