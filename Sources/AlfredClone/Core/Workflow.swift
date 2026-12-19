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
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                p.arguments = ["-e", source]
                let err = Pipe()
                p.standardError = err
                do { try p.run() } catch {
                    DispatchQueue.main.async { showError(error.localizedDescription) }
                    return
                }
                p.waitUntilExit()
                if p.terminationStatus != 0 {
                    let msg = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "AppleScript 执行失败"
                    DispatchQueue.main.async { showError(msg) }
                }
            }

        case .script:
            let script = workflow.payload.replacingOccurrences(of: "{query}", with: arg)
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/zsh")
                p.arguments = ["-lc", script]
                var env = ProcessInfo.processInfo.environment
                env["WF_ARG"] = arg
                env["WF_QUERY"] = arg
                p.environment = env
                let out = Pipe()
                let err = Pipe()
                if workflow.captureOutput {
                    p.standardOutput = out
                    p.standardError = err
                }
                do { try p.run() } catch {
                    DispatchQueue.main.async { showError(error.localizedDescription) }
                    return
                }
                if workflow.captureOutput {
                    let data = out.fileHandleForReading.readDataToEndOfFile()
                    p.waitUntilExit()
                    let output = String(data: data, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let status = p.terminationStatus
                    let errData = err.fileHandleForReading.readDataToEndOfFile()
                    DispatchQueue.main.async {
                        if status != 0 {
                            let e = String(data: errData, encoding: .utf8) ?? "脚本执行失败"
                            showError(e)
                        } else if output.isEmpty {
                            showError("脚本没有输出")
                        } else {
                            ClipboardUtil.copy(output)
                            LargeTypeWindow.show(output)
                        }
                    }
                } else {
                    p.waitUntilExit()
                    if p.terminationStatus != 0 {
                        DispatchQueue.main.async { showError("脚本执行失败（退出码 \(p.terminationStatus)）") }
                    }
                }
            }
        }
    }

    private static func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "工作流执行失败"
        alert.informativeText = message
        alert.runModal()
    }
}
