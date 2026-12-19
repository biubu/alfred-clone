import AppKit
import Quartz

/// 启动器内的 Quick Look 预览。
/// 使用系统 QLPreviewPanel；关闭面板后把键盘焦点交还给启动器。
final class QuickLookController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookController()

    private var urls: [URL] = []
    /// 从发起预览到预览面板关闭期间为 true（覆盖 resignKey 通知早于 isVisible 更新的瞬间）。
    private(set) var isActive = false

    var isVisible: Bool {
        QLPreviewPanel.shared()?.isVisible == true
    }

    private override init() {
        super.init()
    }

    func toggle(for urls: [URL]) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible || isActive {
            dismiss(panel)
            return
        }
        guard !urls.isEmpty else { return }
        self.urls = urls
        isActive = true
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        guard let panel = QLPreviewPanel.shared(), panel.isVisible || isActive else { return }
        dismiss(panel)
    }

    private func dismiss(_ panel: QLPreviewPanel) {
        panel.orderOut(nil)
        endSession()
    }

    private func endSession() {
        guard isActive else { return }
        isActive = false
        DispatchQueue.main.async {
            LauncherController.shared.refocus()
        }
    }

    // MARK: QLPreviewPanelDataSource

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        urls.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        guard urls.indices.contains(index) else { return nil }
        return urls[index] as NSURL
    }

    // MARK: QLPreviewPanelDelegate

    /// 在预览面板里按空格或 ⎋ 也能直接关闭。
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown, event.keyCode == 49 || event.keyCode == 53 else {
            return false
        }
        dismiss(panel)
        return true
    }

    func previewPanelDidEnd(_ panel: QLPreviewPanel!) {
        endSession()
    }
}
