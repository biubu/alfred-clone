import AppKit
import SwiftUI

@main
struct AlfredCloneApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            Button("显示启动器") {
                LauncherController.shared.show()
            }
            Button("剪贴板历史") {
                LauncherController.shared.showClipboard()
            }
            Divider()
            Button("设置…") {
                SettingsWindowController.shared.show()
            }
            .keyboardShortcut(",", modifiers: .command)
            Button("重建应用索引") {
                AppIndex.shared.reload()
            }
            Divider()
            Button("退出 Alfred Clone") {
                ClipboardStore.shared.flush()
                PreferencesStore.shared.save()
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            Image(systemName: "command.circle.fill")
        }
        .menuBarExtraStyle(.menu)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var instanceLockFD: Int32 = -1
    private var showRequestObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        if CommandLine.arguments.contains("--selftest") {
            SelfTest.run()
        }

        // 单实例：重复启动时通知已运行的实例呼出启动器，然后退出。
        // 否则两个进程会同时轮询剪贴板、写同一份 JSON，且热键注册失败。
        guard acquireInstanceLock() else {
            DistributedNotificationCenter.default().postNotificationName(.launcherShowRequest,
                                                                         object: nil,
                                                                         userInfo: nil,
                                                                         deliverImmediately: true)
            // 直接退出，避免 applicationWillTerminate 里的 flush/save 覆盖运行中实例的数据。
            exit(0)
        }
        showRequestObserver = DistributedNotificationCenter.default().addObserver(
            forName: .launcherShowRequest, object: nil, queue: .main
        ) { _ in
            LauncherController.shared.show()
        }

        let store = PreferencesStore.shared
        let prefs = store.prefs

        HotKeyManager.shared.handler = {
            LauncherController.shared.toggle()
        }
        let hotKeyOK = HotKeyManager.shared.register(prefs.hotkey)
        NSLog("AlfredClone: hotkey %@ registered: %@",
              prefs.hotkey.displayString, hotKeyOK ? "yes" : "no")

        ClipboardStore.shared.applyLimit()
        ClipboardStore.shared.setMonitoring(prefs.clipboard.enabled)
        AppIndex.shared.load()

        var initialQuery: String?
        for argument in CommandLine.arguments {
            if argument.hasPrefix("--query=") {
                initialQuery = String(argument.dropFirst("--query=".count))
            }
        }
        let shouldShow = CommandLine.arguments.contains("--show") || initialQuery != nil
        let isFirstLaunch = prefs.firstLaunch
        if isFirstLaunch {
            store.prefs.firstLaunch = false
        }

        if CommandLine.arguments.contains("--keytest") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                LauncherController.shared.runKeyTest()
            }
            return
        }

        if CommandLine.arguments.contains("--imtest") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                LauncherController.shared.runInputMethodTest()
            }
            return
        }

        if shouldShow || isFirstLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                LauncherController.shared.show(initialQuery: initialQuery)
            }
        }

        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                SettingsWindowController.shared.show()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        ClipboardStore.shared.flush()
        PreferencesStore.shared.save()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// 用 flock 持有进程级文件锁；进程退出（包括崩溃）时内核会自动释放。
    private func acquireInstanceLock() -> Bool {
        let path = AppPaths.applicationSupport.appendingPathComponent(".instance.lock").path
        let fd = open(path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return true }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            close(fd)
            return false
        }
        instanceLockFD = fd
        return true
    }
}

extension Notification.Name {
    static let launcherShowRequest = Notification.Name("AlfredClone.launcherShowRequest")
}
