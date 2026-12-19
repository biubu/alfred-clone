import AppKit
import Foundation

enum AppPaths {
    static var applicationSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("AlfredClone", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var clipboardImages: URL {
        let dir = applicationSupport.appendingPathComponent("ClipboardImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        return dir
    }

    static func abbreviated(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home { return "~" }
        if path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}

enum ClipboardUtil {
    static func copy(_ string: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(string, forType: .string)
    }

    static func copyFileURLs(_ urls: [URL]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
    }
}

enum FileActions {
    static func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    static func open(_ path: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    static func openInTerminal(_ path: String) {
        let dir = (path as NSString).deletingLastPathComponent
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-a", "Terminal", dir.isEmpty ? path : dir]
        try? p.run()
    }

    static func moveToTrash(_ path: String) {
        do {
            try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
        } catch {
            let alert = NSAlert()
            alert.messageText = "无法移到废纸篓"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    static func confirm(_ title: String, _ message: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "确定")
        return alert.runModal() == .alertSecondButtonReturn
    }
}

enum ProcessRunner {
    struct Output {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    /// 并发读取 stdout / stderr 后再等待退出。
    /// 若只读 stdout、把 stderr 留在管道里，子进程写满 64KB 管道缓冲区就会永久阻塞。
    static func run(_ executable: String,
                    arguments: [String],
                    environment: [String: String]? = nil) -> Output? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let environment { process.environment = environment }

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            return nil
        }

        final class DataBox: @unchecked Sendable {
            var data = Data()
        }
        let outBox = DataBox()
        let errBox = DataBox()
        let group = DispatchGroup()

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outBox.data = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.wait()
        process.waitUntilExit()

        return Output(status: process.terminationStatus,
                      stdout: String(data: outBox.data, encoding: .utf8) ?? "",
                      stderr: String(data: errBox.data, encoding: .utf8) ?? "")
    }
}

enum Shell {
    @discardableResult
    static func run(_ command: String, arguments: [String] = [], capture: Bool = false) -> String? {
        if capture {
            return ProcessRunner.run(command, arguments: arguments)?.stdout
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: command)
        p.arguments = arguments
        do {
            try p.run()
        } catch {
            return nil
        }
        return nil
    }

    static func zsh(_ script: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            _ = run("/bin/zsh", arguments: ["-lc", script])
        }
    }

    static func osascript(_ source: String, completion: (() -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            _ = run("/usr/bin/osascript", arguments: ["-e", source])
            if let completion {
                DispatchQueue.main.async(execute: completion)
            }
        }
    }
}
