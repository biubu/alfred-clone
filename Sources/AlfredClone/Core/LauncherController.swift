import AppKit
import Combine
import SwiftUI

final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        LauncherController.shared.handleEscape()
    }
}

final class LauncherController: NSObject, NSWindowDelegate {
    static let shared = LauncherController()

    private let model = LauncherModel()
    private var panel: LauncherPanel?
    private var cancellables = Set<AnyCancellable>()
    private var keyMonitor: Any?
    private var topY: CGFloat = 0
    private var lastShowDate = Date.distantPast
    private let preferredWidth: CGFloat = 720
    /// 呼出启动器前的最前台应用，隐藏时把焦点还回去。
    private var previousApp: NSRunningApplication?

    private override init() {
        super.init()
        model.onHide = { [weak self] in self?.hide() }

        model.$results
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.resizePanel() }
            .store(in: &cancellables)

        PreferencesStore.shared.$prefs
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.resizePanel() }
            .store(in: &cancellables)
    }

    // MARK: Show / hide

    func show(initialQuery: String? = nil) {
        ensurePanel()
        guard let panel else { return }

        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = front
        }

        positionPanel()
        model.prepareForShow(initialQuery: initialQuery)
        resizePanel()

        lastShowDate = Date()
        NSApp.activate(ignoringOtherApps: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        installKeyMonitor()

        DispatchQueue.main.async { [weak self] in
            self?.model.focusToken += 1
        }
    }

    func showClipboard() {
        show(initialQuery: "clip")
    }

    /// - Parameter restoreFocus: 为 true 时把焦点还给呼出前的应用。
    ///   用户主动点击其他应用导致失焦（windowDidResignKey）时必须传 false，否则会把焦点抢回来。
    func hide(restoreFocus: Bool = true) {
        guard let panel, panel.isVisible else { return }
        removeKeyMonitor()
        model.prepareForHide()
        panel.orderOut(nil)

        if restoreFocus, let app = previousApp,
           !app.isTerminated,
           app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            app.activate(options: [])
        }
        previousApp = nil
    }

    /// 供面板的 `cancelOperation` 复用与键盘 ⎋ 相同的分级逻辑：
    /// 先收起动作面板，再清空查询，最后才隐藏；输入法组字期间不会直接关闭。
    func handleEscape() {
        model.handleEscape()
    }

    /// Quick Look 关闭后把键盘焦点还给仍可见的启动器面板。
    func refocus() {
        guard let panel, panel.isVisible else { return }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
        installKeyMonitor()
        model.focusToken += 1
    }

    func toggle() {
        if let panel, panel.isVisible {
            hide()
        } else {
            show()
        }
    }

    // MARK: Panel plumbing

    private func ensurePanel() {
        guard panel == nil else { return }
        let rect = NSRect(x: 0, y: 0, width: preferredWidth, height: 480)
        let panel = LauncherPanel(contentRect: rect,
                                  styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered,
                                  defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovableByWindowBackground = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.delegate = self

        let root = LauncherView(model: model, onHide: { [weak self] in self?.hide() })
        let hosting = NSHostingView(rootView: root)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        self.panel = panel
    }

    private func activeScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func positionPanel() {
        guard let panel, let screen = activeScreen() else { return }
        let visible = screen.visibleFrame
        let height = desiredHeight()
        let width = min(preferredWidth, max(420, visible.width - 80))
        let x = visible.midX - width / 2
        let margin = max(56, visible.height * 0.14)
        topY = visible.maxY - margin
        var y = topY - height
        y = max(visible.minY + 12, y)
        let frame = NSRect(x: x, y: y, width: width, height: height)
        panel.setFrame(frame, display: false)
    }

    private func desiredHeight() -> CGFloat {
        let theme = LauncherTheme(config: PreferencesStore.shared.prefs.theme)
        let rows = max(1, min(model.results.count, 8))
        let listHeight = CGFloat(rows) * theme.rowHeight
            + CGFloat(max(0, rows - 1)) * 2
            + 16
        let total = 64 + 1 + listHeight + 38
        return min(max(total, 210), 640)
    }

    private func resizePanel() {
        guard let panel, panel.isVisible else { return }
        let height = desiredHeight()
        let current = panel.frame
        let y = current.maxY - height
        panel.setFrame(NSRect(x: current.origin.x, y: y, width: current.width, height: height),
                       display: true)
    }

    // MARK: Diagnostics

    func runKeyTest() {
        show(initialQuery: "calc")
        guard let panel else { return }

        let model = self.model
        let windowNumber = panel.windowNumber

        func postKey(_ keyCode: UInt16, _ characters: String) {
            guard let event = NSEvent.keyEvent(with: .keyDown,
                                               location: .zero,
                                               modifierFlags: [],
                                               timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: windowNumber,
                                               context: nil,
                                               characters: characters,
                                               charactersIgnoringModifiers: characters,
                                               isARepeat: false,
                                               keyCode: keyCode) else {
                NSLog("KEYTEST: failed to create event %d", keyCode)
                return
            }
            NSApp.postEvent(event, atStart: false)
        }

        func log(_ label: String) {
            NSLog("KEYTEST %@ → index=%d result=%@ actions=%@ actionIndex=%d",
                  label,
                  model.selectedIndex,
                  model.selectedResult?.title ?? "nil",
                  model.actionsVisible ? "yes" : "no",
                  model.actionIndex)
        }

        let down = "\u{F701}"
        let up = "\u{F700}"

        log("initial")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { postKey(125, down) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { log("down#1") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.80) { postKey(125, down) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) { log("down#2") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.30) { postKey(126, up) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.55) { log("up#1") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.80) { postKey(48, "\t") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.05) { log("tab") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.30) { postKey(53, "\u{1B}") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.55) { log("esc") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.80) {
            NSLog("KEYTEST: about to press return on %@", model.selectedResult?.title ?? "nil")
            postKey(36, "\r")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.40) {
            NSLog("KEYTEST: panel visible=%@ (expected no)", panel.isVisible ? "yes" : "no")
            log("return")
        }
    }

    func runInputMethodTest() {
        show(initialQuery: "calc")
        guard let panel else { return }

        let model = self.model
        let windowNumber = panel.windowNumber

        func postReturn() {
            guard let event = NSEvent.keyEvent(with: .keyDown,
                                               location: .zero,
                                               modifierFlags: [],
                                               timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: windowNumber,
                                               context: nil,
                                               characters: "\r",
                                               charactersIgnoringModifiers: "\r",
                                               isARepeat: false,
                                               keyCode: 36) else { return }
            NSApp.postEvent(event, atStart: false)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard let editor = panel.firstResponder as? NSTextView else {
                NSLog("IMTEST: no field editor, firstResponder=%@", String(describing: panel.firstResponder))
                return
            }
            let caret = editor.selectedRange()
            editor.setMarkedText("zhong",
                                 selectedRange: NSRange(location: 5, length: 0),
                                 replacementRange: NSRange(location: caret.location, length: 0))
            NSLog("IMTEST: composing=%@ marked=%@",
                  self.isComposingText() ? "yes" : "no",
                  editor.hasMarkedText() ? "yes" : "no")

            postReturn()

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                NSLog("IMTEST after commit → marked=%@ composing=%@ panelVisible=%@ index=%d query=%@ editorFocus=%@",
                      editor.hasMarkedText() ? "yes" : "no",
                      self.isComposingText() ? "yes" : "no",
                      panel.isVisible ? "yes" : "no",
                      model.selectedIndex,
                      model.query,
                      panel.firstResponder is NSTextView ? "yes" : "no")
                // 组字结束后，再按 ⏎ 应正常执行选中结果。
                postReturn()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    NSLog("IMTEST second return → panelVisible=%@ (expected no)",
                          panel.isVisible ? "yes" : "no")
                    self.hide()
                }
            }
        }
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        // Quick Look 预览面板成为 key window 时不算"用户离开启动器"。
        if QuickLookController.shared.isActive || QuickLookController.shared.isVisible { return }
        guard Date().timeIntervalSince(lastShowDate) > 0.25 else { return }
        hide(restoreFocus: false)
    }

    // MARK: Key monitor

    /// 输入法正在组字（拼音/候选窗口）时，键盘事件必须交还给文本系统。
    private func isComposingText() -> Bool {
        if let textView = panel?.firstResponder as? NSTextView, textView.hasMarkedText() {
            return true
        }
        if let textView = panel?.fieldEditor(false, for: nil) as? NSTextView, textView.hasMarkedText() {
            return true
        }
        if let client = NSTextInputContext.current?.client, client.hasMarkedText() {
            return true
        }
        return false
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let panel = self.panel, panel.isKeyWindow else { return event }
            // 新的按键到来，上一次交还给输入法的按键不应再影响命令处理。
            self.model.resetIMEPassthrough()
            // 组字期间（含 ↑↓ 选候选、⏎ 上屏、⎋ 取消组字）不抢占按键；
            // ⌘ 组合键仍交给应用处理。
            if !event.modifierFlags.contains(.command), self.isComposingText() {
                self.model.noteIMEPassthrough()
                return event
            }
            return self.model.handleKey(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
    }
}
