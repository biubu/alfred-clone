import AppKit
import Foundation

enum WorkflowType: String, Codable, CaseIterable, Identifiable {
    case url
    case script
    case appleScript

    var id: String { rawValue }

    var label: String {
        switch self {
        case .url: return "打开网址"
        case .script: return "Shell 脚本"
        case .appleScript: return "AppleScript"
        }
    }

    var symbol: String {
        switch self {
        case .url: return "globe"
        case .script: return "terminal"
        case .appleScript: return "applescript"
        }
    }
}

struct Workflow: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var keyword: String = ""
    var title: String = ""
    var subtitle: String = ""
    var type: WorkflowType = .url
    var payload: String = ""
    var icon: String = "bolt.fill"
    var captureOutput: Bool = false

    static var defaults: [Workflow] {
        [
            Workflow(keyword: "gh", title: "在 GitHub 搜索", subtitle: "输入关键字搜索 GitHub 仓库",
                     type: .url, payload: "https://github.com/search?q={query}",
                     icon: "chevron.left.forwardslash.chevron.right"),
            Workflow(keyword: "so", title: "搜索 Stack Overflow", subtitle: "输入关键字搜索技术问答",
                     type: .url, payload: "https://stackoverflow.com/search?q={query}",
                     icon: "questionmark.bubble"),
            Workflow(keyword: "wiki", title: "搜索维基百科", subtitle: "输入关键字搜索维基百科",
                     type: .url, payload: "https://zh.wikipedia.org/w/index.php?search={query}",
                     icon: "book"),
            Workflow(keyword: "date", title: "当前日期时间", subtitle: "复制系统时间到剪贴板",
                     type: .script, payload: "date \"+%Y-%m-%d %H:%M:%S\"",
                     icon: "clock", captureOutput: true),
            Workflow(keyword: "uuid", title: "生成 UUID", subtitle: "复制一个新 UUID 到剪贴板",
                     type: .script, payload: "uuidgen",
                     icon: "number", captureOutput: true)
        ]
    }
}

enum WorkflowRunner {
    static func run(_ workflow: Workflow, argument: String) {
        let arg = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        switch workflow.type {
        case .url:
            var raw = workflow.payload
            let encoded = arg.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? arg
            if raw.contains("{query}") {
                raw = raw.replacingOccurrences(of: "{query}", with: encoded)
            } else if !arg.isEmpty {
                raw += encoded
            }
            guard let url = URL(string: raw) else { showError("无效的网址：\(raw)"); return }
            NSWorkspace.shared.open(url)

        case .appleScript:
            let source = workflow.payload.replacingOccurrences(of: "{query}", with: arg)
            DispatchQueue.global(qos: .userInitiated).async {
                guard let result = ProcessRunner.run("/usr/bin/osascript", arguments: ["-e", source]) else {
                    showError("无法启动 osascript")
                    return
                }
                if result.status != 0 {
                    showError(result.stderr.isEmpty ? "AppleScript 执行失败" : result.stderr)
                }
            }

        case .script:
            let script = workflow.payload.replacingOccurrences(of: "{query}", with: arg)
            let captureOutput = workflow.captureOutput
            DispatchQueue.global(qos: .userInitiated).async {
                var env = ProcessInfo.processInfo.environment
                env["WF_ARG"] = arg
                env["WF_QUERY"] = arg

                if captureOutput {
                    guard let result = ProcessRunner.run("/bin/zsh", arguments: ["-lc", script], environment: env) else {
                        showError("无法启动 zsh")
                        return
                    }
                    let output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                    DispatchQueue.main.async {
                        if result.status != 0 {
                            showError(result.stderr.isEmpty ? "脚本执行失败（退出码 \(result.status)）" : result.stderr)
                        } else if output.isEmpty {
                            showError("脚本没有输出")
                        } else {
                            ClipboardUtil.copy(output)
                            LargeTypeWindow.show(output)
                        }
                    }
                } else {
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/bin/zsh")
                    p.arguments = ["-lc", script]
                    p.environment = env
                    do { try p.run() } catch {
                        showError(error.localizedDescription)
                        return
                    }
                    p.waitUntilExit()
                    if p.terminationStatus != 0 {
                        showError("脚本执行失败（退出码 \(p.terminationStatus)）")
                    }
                }
            }
        }
    }

    private static func showError(_ message: String) {
        DispatchQueue.main.async {
            // 菜单栏常驻应用不会自动到前台，否则弹窗可能藏在其他窗口后面。
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "工作流执行失败"
            alert.informativeText = message
            alert.runModal()
        }
    }
}
