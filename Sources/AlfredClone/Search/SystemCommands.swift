import AppKit
import Darwin
import Foundation

struct SystemCommand: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let aliases: String
    let symbol: String
    let run: () -> Void
}

enum SystemCommands {
    static var all: [SystemCommand] {
        [
            SystemCommand(id: "preferences",
                          title: "打开偏好设置",
                          subtitle: "Alfred Clone 设置",
                          aliases: "settings preferences 设置 偏好",
                          symbol: "gearshape",
                          run: { SettingsWindowController.shared.show() }),

            SystemCommand(id: "clipboard",
                          title: "剪贴板历史",
                          subtitle: "浏览最近复制的文本、图片和文件",
                          aliases: "clipboard clip history 剪贴板 历史",
                          symbol: "doc.on.clipboard",
                          run: { LauncherController.shared.showClipboard() }),

            SystemCommand(id: "lock",
                          title: "锁定屏幕",
                          subtitle: "立即锁定 Mac",
                          aliases: "lock screen 锁定 锁屏",
                          symbol: "lock",
                          run: { SystemControl.lockScreen() }),

            SystemCommand(id: "sleep",
                          title: "睡眠",
                          subtitle: "让 Mac 进入睡眠",
                          aliases: "sleep 睡眠",
                          symbol: "moon.zzz",
                          run: { Shell.zsh("pmset sleepnow") }),

            SystemCommand(id: "darkmode",
                          title: "切换深色模式",
                          subtitle: "在深色与浅色外观之间切换",
                          aliases: "dark mode appearance 深色 浅色 外观",
                          symbol: "circle.lefthalf.filled",
                          run: {
                              Shell.osascript("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")
                          }),

            SystemCommand(id: "screenshot",
                          title: "截屏",
                          subtitle: "区域截图并保存到桌面",
                          aliases: "screenshot capture 截屏 截图",
                          symbol: "camera",
                          run: {
                              let df = DateFormatter()
                              df.dateFormat = "yyyy-MM-dd HH.mm.ss"
                              let name = "屏幕截图 \(df.string(from: Date())).png"
                              let dest = NSHomeDirectory() + "/Desktop/" + name
                              Shell.zsh("screencapture -i \"\(dest)\"")
                          }),

            SystemCommand(id: "emptytrash",
                          title: "清空废纸篓",
                          subtitle: "永久删除废纸篓中的所有项目",
                          aliases: "empty trash 清空 废纸篓",
                          symbol: "trash",
                          run: {
                              NSApp.activate(ignoringOtherApps: true)
                              guard FileActions.confirm("清空废纸篓？", "此操作不可撤销。") else { return }
                              let fm = FileManager.default
                              let trash = NSHomeDirectory() + "/.Trash"
                              if let contents = try? fm.contentsOfDirectory(atPath: trash) {
                                  for name in contents {
                                      try? fm.removeItem(atPath: trash + "/" + name)
                                  }
                              }
                          }),

            SystemCommand(id: "reindex",
                          title: "重建应用索引",
                          subtitle: "重新扫描 /Applications 中的应用",
                          aliases: "reindex refresh index 索引 刷新",
                          symbol: "arrow.clockwise",
                          run: {
                              AppIndex.shared.reload()
                              LargeTypeWindow.show("正在重建索引…")
                          }),

            SystemCommand(id: "restart",
                          title: "重新启动",
                          subtitle: "重启 Mac",
                          aliases: "restart reboot 重启 重新启动",
                          symbol: "power",
                          run: {
                              NSApp.activate(ignoringOtherApps: true)
                              guard FileActions.confirm("重新启动？", "Mac 将立即重新启动。") else { return }
                              Shell.osascript("tell application \"System Events\" to restart")
                          }),

            SystemCommand(id: "shutdown",
                          title: "关机",
                          subtitle: "关闭 Mac",
                          aliases: "shutdown 关机",
                          symbol: "power.circle",
                          run: {
                              NSApp.activate(ignoringOtherApps: true)
                              guard FileActions.confirm("关机？", "Mac 将立即关机。") else { return }
                              Shell.osascript("tell application \"System Events\" to shut down")
                          }),

            SystemCommand(id: "logout",
                          title: "注销",
                          subtitle: "退出当前用户会话",
                          aliases: "logout 注销",
                          symbol: "person.crop.circle.badge.xmark",
                          run: {
                              NSApp.activate(ignoringOtherApps: true)
                              guard FileActions.confirm("注销？", "所有应用将被关闭。") else { return }
                              Shell.osascript("tell application \"System Events\" to log out")
                          }),

            SystemCommand(id: "quit",
                          title: "退出 Alfred Clone",
                          subtitle: "关闭启动器与菜单栏图标",
                          aliases: "quit exit 退出",
                          symbol: "xmark.circle",
                          run: {
                              ClipboardStore.shared.flush()
                              PreferencesStore.shared.save()
                              NSApp.terminate(nil)
                          })
        ]
    }

    static func match(_ query: String) -> [(SystemCommand, Int)] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        return all.compactMap { cmd -> (SystemCommand, Int)? in
            let titleScore = FuzzyMatcher.score(query: q, candidate: cmd.title)
            let aliasScore = FuzzyMatcher.score(query: q, candidate: cmd.aliases)
            guard let score = [titleScore, aliasScore].compactMap({ $0 }).max() else { return nil }
            return (cmd, score)
        }
        .sorted { $0.1 > $1.1 }
    }
}

enum SystemControl {
    /// 真正锁定屏幕（等同 Ctrl⌘Q）。
    /// macOS 没有公开的锁屏 API，这里优先调用 login.framework 的 SACLockScreenImmediate，
    /// 失败时退回 `pmset displaysleepnow`（仅关显示器，是否立即锁定取决于系统设置）。
    static func lockScreen() {
        let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        if let handle = dlopen(path, RTLD_LAZY) {
            if let symbol = dlsym(handle, "SACLockScreenImmediate") {
                typealias LockFunction = @convention(c) () -> Int32
                let lock = unsafeBitCast(symbol, to: LockFunction.self)
                if lock() == 0 { return }
            }
            // 不 dlclose：避免函数仍在执行时卸载所在镜像；句柄仅一个，常驻无妨。
        }
        Shell.zsh("pmset displaysleepnow")
    }
}
