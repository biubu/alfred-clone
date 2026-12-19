import AppKit
import SwiftUI

private final class LargeTypePanel: NSPanel {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 || event.keyCode == 36 {
            onDismiss?()
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        onDismiss?()
    }
}

private struct LargeTypeView: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.88)
            Text(text)
                .font(.system(size: 96, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(4)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.2)
                .padding(64)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { onClose() }
    }
}

final class LargeTypeWindow {
    static let shared = LargeTypeWindow()

    private var panel: LargeTypePanel?
    private var dismissWork: DispatchWorkItem?

    private init() {}

    static func show(_ text: String) {
        shared.present(text)
    }

    private func present(_ text: String) {
        close()

        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = screen.visibleFrame
        let width = min(frame.width * 0.72, 1100)
        let height = min(frame.height * 0.42, 460)
        let rect = NSRect(x: frame.midX - width / 2,
                          y: frame.midY - height / 2,
                          width: width,
                          height: height)

        let panel = LargeTypePanel(contentRect: rect,
                                   styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered,
                                   defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.onDismiss = { [weak self] in self?.close() }
        panel.contentView = NSHostingView(rootView: LargeTypeView(text: text) { [weak self] in
            self?.close()
        })

        self.panel = panel
        panel.orderFrontRegardless()

        let work = DispatchWorkItem { [weak self] in self?.close() }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    func close() {
        dismissWork?.cancel()
        dismissWork = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
