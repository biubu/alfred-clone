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
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        if CommandLine.arguments.contains("--selftest") {
            SelfTest.run()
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
}
