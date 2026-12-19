import AppKit
import Combine
import Foundation

enum IconSpec: Equatable {
    case app(String)
    case file(String)
    case system(String)
}

struct ResultAction: Identifiable {
    let id = UUID()
    let title: String
    let symbol: String
    let run: () -> Void
}

final class SearchResult: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let kindLabel: String
    let icon: IconSpec
    let actions: [ResultAction]
    /// 可通过 ⌘Y / 动作面板调用 Quick Look 的文件列表。
    let previewURLs: [URL]
    /// 标题中与查询匹配的字符下标（按原字符串的 Character 偏移），用于高亮。
    let titleHighlights: [Int]

    init(id: String,
         title: String,
         subtitle: String,
         kindLabel: String,
         icon: IconSpec,
         actions: [ResultAction],
         previewURLs: [URL] = [],
         titleHighlights: [Int] = []) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kindLabel = kindLabel
        self.icon = icon
        self.actions = actions
        self.previewURLs = previewURLs
        self.titleHighlights = titleHighlights
    }
}

final class LauncherModel: ObservableObject {
    @Published var query: String = "" {
        didSet {
            guard query != oldValue, !suppressQueryChange else { return }
            queryDidChange()
        }
    }
    @Published private(set) var results: [SearchResult] = []
    @Published var selectedIndex = 0
    @Published var actionsVisible = false
    @Published var actionIndex = 0
    @Published var focusToken = 0
    @Published private(set) var isClipboardMode = false

    var onHide: (() -> Void)?

    private let fileSearch = FileSearch()
    private var cancellables = Set<AnyCancellable>()
    private var coreResults: [SearchResult] = []
    private var fileResults: [SearchResult] = []
    private var webResults: [SearchResult] = []
    private var fileWork: DispatchWorkItem?
    private var refreshWork: DispatchWorkItem?
    private var fileGeneration = 0
    private var isVisible = false
    private var suppressQueryChange = false

    init() {
        AppIndex.shared.$apps
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleRefresh() }
            .store(in: &cancellables)

        PreferencesStore.shared.$prefs
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.scheduleRefresh()
                self?.scheduleFileSearch()
            }
            .store(in: &cancellables)

        ClipboardStore.shared.$items
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isClipboardMode else { return }
                self.scheduleRefresh()
            }
            .store(in: &cancellables)
    }

    // MARK: Lifecycle

    func prepareForShow(initialQuery: String? = nil) {
        isVisible = true
        actionsVisible = false
        actionIndex = 0
        selectedIndex = 0
        // 静默赋值：避免 didSet 触发一次搜索，紧接着又手动 refresh/schedule 跑第二遍。
        suppressQueryChange = true
        if let initialQuery {
            query = initialQuery
        } else if !query.isEmpty {
            query = ""
        }
        suppressQueryChange = false
        refresh(keepSelection: false)
        scheduleFileSearch()
        focusToken += 1
    }

    func prepareForHide() {
        isVisible = false
        QuickLookController.shared.close()
        fileWork?.cancel()
        fileWork = nil
        fileSearch.cancel()
        fileGeneration += 1
        actionsVisible = false
        actionIndex = 0
    }

    // MARK: Search

    private func queryDidChange() {
        fileWork?.cancel()
        fileWork = nil
        fileSearch.cancel()
        fileGeneration += 1
        fileResults = []
        actionsVisible = false
        actionIndex = 0
        refresh(keepSelection: false)
        scheduleFileSearch()
    }

    private func scheduleRefresh() {
        refreshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.refresh(keepSelection: true)
        }
        refreshWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    private func refresh(keepSelection: Bool) {
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = raw.lowercased()
        let prefs = PreferencesStore.shared.prefs
        var core: [SearchResult] = []

        let clipFilter: String? = {
            if lower == "clip" || lower == "cb" { return "" }
            if lower.hasPrefix("clip ") { return String(lower.dropFirst(5)) }
            if lower.hasPrefix("cb ") { return String(lower.dropFirst(3)) }
            return nil
        }()

        if let filter = clipFilter {
            isClipboardMode = true
            fileResults = []
            webResults = []
            core = clipboardResults(filter: filter)
        } else {
            isClipboardMode = false

            if let value = Calculator.evaluateIfExpression(raw) {
                core.append(calculationResult(value: value, expression: raw))
            }

            if raw.isEmpty {
                core.append(contentsOf: emptyQueryResults())
            } else {
                core.append(contentsOf: workflowResults(query: raw, lower: lower, workflows: prefs.workflows))
                core.append(contentsOf: appResults(query: raw))
                core.append(contentsOf: commandResults(query: raw))
            }

            webResults = buildWebResults(query: raw, prefs: prefs)
        }

        coreResults = core
        merge(keepSelection: keepSelection)
    }

    private func scheduleFileSearch() {
        let prefs = PreferencesStore.shared.prefs
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isClipboardMode,
              prefs.search.fileSearchEnabled,
              raw.count >= 2,
              !raw.hasPrefix("=") else {
            fileResults = []
            merge(keepSelection: true)
            return
        }

        fileWork?.cancel()
        fileGeneration += 1
        let generation = fileGeneration
        let limit = max(1, prefs.search.fileResultLimit)

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.fileSearch.search(raw, limit: limit) { [weak self] paths in
                guard let self, self.fileGeneration == generation else { return }
                self.fileResults = paths.map { self.fileResult(path: $0, query: raw) }
                self.merge(keepSelection: true)
            }
        }
        fileWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private func merge(keepSelection: Bool) {
        let selectedID: String? = (!keepSelection || !results.indices.contains(selectedIndex))
            ? nil : results[selectedIndex].id

        var all: [SearchResult]
        if isClipboardMode {
            all = coreResults
        } else {
            all = coreResults + fileResults + webResults
        }

        let limit = max(5, PreferencesStore.shared.prefs.search.maxResults)
        if all.count > limit { all = Array(all.prefix(limit)) }
        results = all

        if let selectedID, let idx = all.firstIndex(where: { $0.id == selectedID }) {
            if selectedID.hasPrefix("web-google-"),
               !isClipboardMode,
               !fileResults.isEmpty,
               let firstNonWeb = all.firstIndex(where: { !$0.id.hasPrefix("web-") }) {
                selectedIndex = firstNonWeb
            } else {
                selectedIndex = idx
            }
        } else if !keepSelection {
            selectedIndex = 0
        } else if all.isEmpty {
            selectedIndex = 0
        } else if selectedIndex >= all.count {
            selectedIndex = all.count - 1
        }

        if actionsVisible {
            let count = currentActions.count
            if count == 0 {
                actionsVisible = false
                actionIndex = 0
            } else {
                actionIndex = min(actionIndex, count - 1)
            }
        }
    }

    // MARK: Result builders

    private func emptyQueryResults() -> [SearchResult] {
        let apps = AppIndex.shared.apps
        guard !apps.isEmpty else { return [] }

        let topPaths = RecentsStore.shared.topPaths(limit: 6)
        var chosen: [AppEntry] = []
        for path in topPaths {
            if let app = apps.first(where: { $0.path == path }), !chosen.contains(where: { $0.path == path }) {
                chosen.append(app)
            }
        }
        if chosen.count < 6 {
            for app in apps where !chosen.contains(where: { $0.path == app.path }) {
                chosen.append(app)
                if chosen.count >= 6 { break }
            }
        }

        var out = chosen.map { appResult($0) }
        out.append(clipboardHintResult())
        out.append(settingsResult())
        return out
    }

    private func appResults(query: String) -> [SearchResult] {
        let apps = AppIndex.shared.apps
        guard !apps.isEmpty else { return [] }

        // query 对所有应用都相同，归一化一次；候选的小写/分词已在扫描时预先算好。
        let normalizedQuery = FuzzyMatcher.normalizedQuery(query)
        var scored: [(AppEntry, Double)] = []
        for app in apps {
            guard let base = appScore(app, normalizedQuery: normalizedQuery) else { continue }
            scored.append((app, Double(base) + RecentsStore.shared.score(for: app.path)))
        }
        scored.sort { $0.1 > $1.1 }
        return scored.prefix(16).map { appResult($0.0, query: query) }
    }

    private func appScore(_ app: AppEntry, normalizedQuery: String) -> Int? {
        var best = FuzzyMatcher.score(normalizedQuery: normalizedQuery, prepared: app.preparedName)
        if let preparedBundleID = app.preparedBundleID,
           let s = FuzzyMatcher.score(normalizedQuery: normalizedQuery, prepared: preparedBundleID) {
            best = max(best ?? 0, s - 800)
        }
        return best
    }

    private func appResult(_ app: AppEntry, query: String = "") -> SearchResult {
        let path = app.path
        var actions: [ResultAction] = [
            ResultAction(title: "打开", symbol: "arrow.up.forward.app") {
                RecentsStore.shared.record(path)
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
            },
            ResultAction(title: "在 Finder 中显示", symbol: "folder") {
                FileActions.reveal(path)
            },
            ResultAction(title: "复制路径", symbol: "doc.on.doc") {
                ClipboardUtil.copy(path)
            }
        ]

        if let bundleID = app.bundleID,
           let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            actions.append(ResultAction(title: "退出应用", symbol: "xmark.octagon") {
                running.terminate()
            })
        }
        actions.append(ResultAction(title: "快速查看", symbol: "eye") {
            QuickLookController.shared.toggle(for: [URL(fileURLWithPath: path)])
        })

        return SearchResult(id: "app-\(path)",
                            title: app.name,
                            subtitle: AppPaths.abbreviated(path),
                            kindLabel: "应用",
                            icon: .app(path),
                            actions: actions,
                            previewURLs: [URL(fileURLWithPath: path)],
                            titleHighlights: FuzzyMatcher.highlightIndices(query: query, candidate: app.name))
    }

    private func workflowResults(query: String, lower: String, workflows: [Workflow]) -> [SearchResult] {
        var out: [SearchResult] = []
        for wf in workflows {
            let keyword = wf.keyword.trimmingCharacters(in: .whitespaces).lowercased()
            guard !keyword.isEmpty else { continue }
            var argument: String?
            if lower == keyword {
                argument = ""
            } else if lower.hasPrefix(keyword + " ") {
                argument = String(query.dropFirst(keyword.count + 1))
            }
            guard let arg = argument else { continue }

            let display: String
            if arg.isEmpty {
                display = wf.title
            } else {
                display = "\(wf.title)：\(arg)"
            }
            let sub = wf.subtitle.isEmpty ? "工作流 · \(wf.keyword)" : "\(wf.subtitle) · \(wf.keyword)"
            let workflow = wf
            let argValue = arg
            let actions: [ResultAction] = [
                ResultAction(title: "运行工作流", symbol: "play.fill") {
                    WorkflowRunner.run(workflow, argument: argValue)
                },
                ResultAction(title: "复制关键字", symbol: "doc.on.doc") {
                    ClipboardUtil.copy(workflow.keyword)
                }
            ]
            out.append(SearchResult(id: "wf-\(wf.id.uuidString)-\(arg)",
                                    title: display,
                                    subtitle: sub,
                                    kindLabel: "工作流",
                                    icon: .system(wf.icon),
                                    actions: actions))
        }
        return out
    }

    private func commandResults(query: String) -> [SearchResult] {
        SystemCommands.match(query).prefix(6).map { entry in
            let cmd = entry.0
            return SearchResult(id: "cmd-\(cmd.id)",
                                title: cmd.title,
                                subtitle: cmd.subtitle,
                                kindLabel: "系统",
                                icon: .system(cmd.symbol),
                                actions: [ResultAction(title: "运行", symbol: "play.fill", run: cmd.run)],
                                titleHighlights: FuzzyMatcher.highlightIndices(query: query, candidate: cmd.title))
        }
    }

    private func clipboardResults(filter: String) -> [SearchResult] {
        let items = ClipboardStore.shared.items
        let filtered: [ClipboardItem]
        if filter.isEmpty {
            filtered = items
        } else {
            filtered = items.filter { item in
                if let searchText = item.searchText {
                    return searchText.contains(filter)
                }
                // 兼容旧版本写入、没有 searchText 的记录。
                return item.previewTitle.lowercased().contains(filter)
                    || (item.text ?? "").lowercased().contains(filter)
                    || (item.appName ?? "").lowercased().contains(filter)
            }
        }

        // 置顶项始终排在前面，其余保持原有时间顺序（稳定分区）。
        let ordered = filtered.filter(\.isPinned) + filtered.filter { !$0.isPinned }

        return ordered.prefix(24).map { item in
            var actions: [ResultAction] = [
                ResultAction(title: "复制到剪贴板", symbol: "doc.on.doc") {
                    ClipboardStore.shared.copyToPasteboard(item)
                },
                ResultAction(title: item.isPinned ? "取消置顶" : "置顶",
                             symbol: item.isPinned ? "pin.slash" : "pin") {
                    ClipboardStore.shared.setPinned(item, !item.isPinned)
                },
                ResultAction(title: "删除这条记录", symbol: "trash") {
                    ClipboardStore.shared.delete(item)
                }
            ]
            let previewURLs: [URL]
            switch item.kind {
            case .image:
                previewURLs = item.filePath.map { [URL(fileURLWithPath: $0)] } ?? []
            case .files:
                previewURLs = (item.text ?? "")
                    .split(separator: "\n")
                    .map { URL(fileURLWithPath: String($0)) }
                    .filter { FileManager.default.fileExists(atPath: $0.path) }
            case .text:
                previewURLs = []
            }

            if item.kind == .image, let path = item.filePath {
                actions.append(ResultAction(title: "在 Finder 中显示", symbol: "folder") {
                    FileActions.reveal(path)
                })
            }
            if !previewURLs.isEmpty {
                actions.append(ResultAction(title: "快速查看", symbol: "eye") {
                    QuickLookController.shared.toggle(for: previewURLs)
                })
            }

            let icon: IconSpec
            switch item.kind {
            case .text: icon = .system("text.alignleft")
            case .files: icon = .system("doc")
            case .image: icon = item.filePath.map { IconSpec.file($0) } ?? .system("photo")
            }

            return SearchResult(id: "clip-\(item.id.uuidString)",
                                title: item.previewTitle,
                                subtitle: item.previewSubtitle,
                                kindLabel: item.kind.label,
                                icon: icon,
                                actions: actions,
                                previewURLs: previewURLs)
        }
    }

    private func calculationResult(value: Double, expression: String) -> SearchResult {
        let formatted = Calculator.format(value)
        let expr = expression.trimmingCharacters(in: .whitespaces)
        var actions = [
            ResultAction(title: "复制计算结果", symbol: "doc.on.doc") {
                ClipboardUtil.copy(formatted)
            },
            ResultAction(title: "复制表达式", symbol: "text.cursor") {
                ClipboardUtil.copy(expr)
            }
        ]
        actions.append(ResultAction(title: "大字号显示", symbol: "textformat.size") {
            LargeTypeWindow.show(formatted)
        })
        return SearchResult(id: "calc-\(expr)",
                            title: formatted,
                            subtitle: "\(expr) — 按 ↩ 复制结果",
                            kindLabel: "计算",
                            icon: .system("equal.square"),
                            actions: actions)
    }

    private func fileResult(path: String, query: String = "") -> SearchResult {
        let url = URL(fileURLWithPath: path)
        let name = FileManager.default.displayName(atPath: path)
        let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        let p = path

        let actions: [ResultAction] = [
            ResultAction(title: "打开", symbol: "arrow.up.forward.app") {
                NSWorkspace.shared.open(URL(fileURLWithPath: p))
                RecentsStore.shared.record(p)
            },
            ResultAction(title: "快速查看", symbol: "eye") {
                QuickLookController.shared.toggle(for: [URL(fileURLWithPath: p)])
            },
            ResultAction(title: "在 Finder 中显示", symbol: "folder") {
                FileActions.reveal(p)
            },
            ResultAction(title: "复制路径", symbol: "doc.on.doc") {
                ClipboardUtil.copy(p)
            },
            ResultAction(title: "在终端中打开", symbol: "terminal") {
                FileActions.openInTerminal(p)
            },
            ResultAction(title: "移到废纸篓", symbol: "trash") {
                FileActions.moveToTrash(p)
            }
        ]

        return SearchResult(id: "file-\(path)",
                            title: name,
                            subtitle: AppPaths.abbreviated(path),
                            kindLabel: isDir ? "文件夹" : "文件",
                            icon: .file(path),
                            actions: actions,
                            previewURLs: [url],
                            titleHighlights: FuzzyMatcher.highlightIndices(query: query, candidate: name))
    }

    private func clipboardHintResult() -> SearchResult {
        cmdResult(id: "hint-clipboard",
                  title: "剪贴板历史",
                  subtitle: "输入 clip 查看最近复制的内容",
                  symbol: "doc.on.clipboard") {
            LauncherController.shared.showClipboard()
        }
    }

    private func settingsResult() -> SearchResult {
        cmdResult(id: "hint-settings",
                  title: "打开偏好设置",
                  subtitle: "快捷键、外观、工作流与剪贴板",
                  symbol: "gearshape") {
            SettingsWindowController.shared.show()
        }
    }

    private func cmdResult(id: String, title: String, subtitle: String, symbol: String, run: @escaping () -> Void) -> SearchResult {
        SearchResult(id: id,
                     title: title,
                     subtitle: subtitle,
                     kindLabel: "命令",
                     icon: .system(symbol),
                     actions: [ResultAction(title: "运行", symbol: "play.fill", run: run)])
    }

    private func buildWebResults(query: String, prefs: AppPreferences) -> [SearchResult] {
        guard prefs.search.webSearchEnabled, !query.isEmpty else { return [] }
        var out: [SearchResult] = []

        if Self.looksLikeURL(query) {
            let raw = query.hasPrefix("http://") || query.hasPrefix("https://") ? query : "https://" + query
            if let url = URL(string: raw) {
                out.append(SearchResult(id: "web-url-\(query)",
                                        title: "打开 \(query)",
                                        subtitle: "在默认浏览器中打开网址",
                                        kindLabel: "网址",
                                        icon: .system("safari"),
                                        actions: [
                                            ResultAction(title: "打开网址", symbol: "arrow.up.forward.app") {
                                                NSWorkspace.shared.open(url)
                                            },
                                            ResultAction(title: "复制网址", symbol: "doc.on.doc") {
                                                ClipboardUtil.copy(raw)
                                            }
                                        ]))
            }
        }

        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&?=#+")
        if let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed),
           let url = URL(string: "https://www.google.com/search?q=\(encoded)") {
            out.append(SearchResult(id: "web-google-\(query)",
                                    title: "在 Google 搜索 “\(query)”",
                                    subtitle: "www.google.com",
                                    kindLabel: "网页",
                                    icon: .system("globe"),
                                    actions: [
                                        ResultAction(title: "搜索", symbol: "magnifyingglass") {
                                            NSWorkspace.shared.open(url)
                                        },
                                        ResultAction(title: "复制搜索网址", symbol: "doc.on.doc") {
                                            ClipboardUtil.copy(url.absoluteString)
                                        }
                                    ]))
        }
        return out
    }

    static func looksLikeURL(_ string: String) -> Bool {
        let s = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(" "), !s.contains("\n") else { return false }
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return true }
        let parts = s.split(separator: ".")
        guard parts.count >= 2, parts.first?.isEmpty == false else { return false }
        let tldPart = parts.last.map(String.init) ?? ""
        let tld = tldPart.split(separator: "/").first.map(String.init) ?? tldPart
        guard tld.count >= 2 else { return false }
        return tld.allSatisfy { $0.isLetter }
    }

    // MARK: Interaction

    var currentActions: [ResultAction] {
        guard results.indices.contains(selectedIndex) else { return [] }
        return results[selectedIndex].actions
    }

    var selectedResult: SearchResult? {
        results.indices.contains(selectedIndex) ? results[selectedIndex] : nil
    }

    func moveSelection(_ delta: Int) {
        if actionsVisible {
            let count = currentActions.count
            guard count > 0 else { return }
            actionIndex = (actionIndex + delta + count) % count
        } else {
            guard !results.isEmpty else { return }
            selectedIndex = (selectedIndex + delta + results.count) % results.count
            actionIndex = 0
        }
    }

    func toggleActions() {
        guard let result = selectedResult, !result.actions.isEmpty else { return }
        actionsVisible.toggle()
        actionIndex = 0
    }

    /// ⌘Y：对当前选中结果打开/关闭 Quick Look。
    func toggleQuickLook() {
        guard let result = selectedResult, !result.previewURLs.isEmpty else { return }
        QuickLookController.shared.toggle(for: result.previewURLs)
    }

    func activateSelection() {
        if actionsVisible {
            guard currentActions.indices.contains(actionIndex) else { return }
            run(currentActions[actionIndex])
        } else if let action = currentActions.first {
            run(action)
        }
    }

    func runAction(at index: Int) {
        guard currentActions.indices.contains(index) else { return }
        run(currentActions[index])
    }

    func openPrimary(at resultIndex: Int) {
        guard results.indices.contains(resultIndex) else { return }
        selectedIndex = resultIndex
        guard let action = results[resultIndex].actions.first else { return }
        run(action)
    }

    func runAction(at actionIndex: Int, resultIndex: Int) {
        guard results.indices.contains(resultIndex) else { return }
        selectedIndex = resultIndex
        let actions = results[resultIndex].actions
        guard actions.indices.contains(actionIndex) else { return }
        run(actions[actionIndex])
    }

    // MARK: Keyboard

    private var imePassthroughPending = false

    func resetIMEPassthrough() {
        imePassthroughPending = false
    }

    func noteIMEPassthrough() {
        imePassthroughPending = true
    }

    private func consumeIMEPassthrough() -> Bool {
        guard imePassthroughPending else { return false }
        imePassthroughPending = false
        return true
    }

    func handleEscape() {
        if actionsVisible {
            actionsVisible = false
            return
        }
        if !query.isEmpty {
            query = ""
            focusToken += 1
            return
        }
        onHide?()
    }

    func handleCommand(_ selector: Selector) -> Bool {
        // 该命令由刚刚交还给输入法的按键（如组字中的 ⏎ 上屏）产生：
        // 交给文本系统自行处理（提交候选/移动光标），但不要触发启动器动作。
        if consumeIMEPassthrough() {
            return false
        }
        switch selector {
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(-1)
            return true
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(1)
            return true
        case #selector(NSResponder.moveLeft(_:)):
            if actionsVisible {
                moveSelection(-1)
                return true
            }
            return false
        case #selector(NSResponder.moveRight(_:)):
            if actionsVisible {
                moveSelection(1)
                return true
            }
            return false
        case #selector(NSResponder.insertNewline(_:)):
            activateSelection()
            return true
        case #selector(NSResponder.insertTab(_:)):
            if !results.isEmpty {
                toggleActions()
                return true
            }
            return false
        case #selector(NSResponder.cancelOperation(_:)):
            handleEscape()
            return true
        default:
            return false
        }
    }

    func handleKey(_ event: NSEvent) -> Bool {
        let command = event.modifierFlags.contains(.command)

        if command, let chars = event.charactersIgnoringModifiers {
            if chars == "y" || chars == "Y" {
                toggleQuickLook()
                return true
            }
            if chars == "," {
                onHide?()
                SettingsWindowController.shared.show()
                return true
            }
            if chars.count == 1, let digit = Int(chars), (1...9).contains(digit) {
                runAction(at: digit - 1)
                return true
            }
        }

        switch event.keyCode {
        case 126: // up
            moveSelection(-1)
            return true
        case 125: // down
            moveSelection(1)
            return true
        case 123: // left
            if actionsVisible {
                moveSelection(-1)
                return true
            }
            return false
        case 124: // right
            if actionsVisible {
                moveSelection(1)
                return true
            }
            return false
        case 48: // tab
            if !results.isEmpty {
                toggleActions()
                return true
            }
            return false
        case 36, 76: // return / keypad enter
            activateSelection()
            return true
        case 53: // escape
            handleEscape()
            return true
        default:
            return false
        }
    }

    private func run(_ action: ResultAction) {
        onHide?()
        actionsVisible = false
        actionIndex = 0
        action.run()
    }
}
