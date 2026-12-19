import AppKit
import Carbon.HIToolbox
import Combine

private func alfredHotKeyHandler(_ callRef: EventHandlerCallRef?,
                                 _ event: EventRef?,
                                 _ userData: UnsafeMutableRawPointer?) -> OSStatus {
    guard let userData else { return noErr }
    let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
    DispatchQueue.main.async {
        manager.trigger()
    }
    return noErr
}

final class HotKeyManager: ObservableObject {
    static let shared = HotKeyManager()

    @Published private(set) var isRegistered = false
    @Published private(set) var errorMessage: String?

    var handler: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var handlerInstalled = false

    private init() {}

    func trigger() {
        handler?()
    }

    @discardableResult
    func register(_ config: HotKeyConfig) -> Bool {
        unregister()
        installHandlerIfNeeded()

        guard config.enabled else {
            isRegistered = false
            errorMessage = nil
            return false
        }

        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x414C4659), id: 1)
        let status = RegisterEventHotKey(config.keyCode,
                                         config.modifiers,
                                         hotKeyID,
                                         GetApplicationEventTarget(),
                                         0,
                                         &ref)
        if status == noErr {
            hotKeyRef = ref
            isRegistered = true
            errorMessage = nil
            return true
        } else {
            hotKeyRef = nil
            isRegistered = false
            errorMessage = "快捷键 \(config.displayString) 注册失败，可能已被其他应用占用。"
            return false
        }
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        isRegistered = false
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(),
                                         alfredHotKeyHandler,
                                         1,
                                         &eventType,
                                         Unmanaged.passUnretained(self).toOpaque(),
                                         &eventHandlerRef)
        handlerInstalled = (status == noErr)
        if status != noErr {
            errorMessage = "无法安装全局快捷键处理器（错误 \(status)）"
        }
    }
}
