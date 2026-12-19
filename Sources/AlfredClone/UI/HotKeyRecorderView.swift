import AppKit
import SwiftUI

struct HotKeyRecorderView: View {
    let config: HotKeyConfig
    let onChange: (HotKeyConfig) -> Void

    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: recording ? "record.circle" : "keyboard")
                .foregroundColor(recording ? .orange : .secondary)

            Text(recording ? "请按下新的组合键…" : config.displayString)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.primary)

            Spacer()

            Text(recording ? "⎋ 取消" : "点击录制")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(recording ? Color.orange : Color.primary.opacity(0.12), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            recording ? stop() : start()
        }
        .onDisappear { stop() }
    }

    private func start() {
        guard !recording else { return }
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            guard NSApp.keyWindow != nil else { return event }
            handle(event)
            return nil
        }
    }

    private func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        recording = false
    }

    private func handle(_ event: NSEvent) {
        if event.keyCode == 53 {
            stop()
            return
        }
        let mods = HotKeyConfig.carbonModifiers(from: event.modifierFlags)
        let isFunctionKey = event.keyCode >= 96 && event.keyCode <= 122
        guard HotKeyConfig.hasStrongModifier(mods) || isFunctionKey else {
            NSSound.beep()
            return
        }
        let newConfig = HotKeyConfig(keyCode: UInt32(event.keyCode), modifiers: mods, enabled: true)
        onChange(newConfig)
        stop()
    }
}
