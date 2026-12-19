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
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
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

enum Shell {
    @discardableResult
    static func run(_ command: String, arguments: [String] = [], capture: Bool = false) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: command)
        p.arguments = arguments
        let pipe = Pipe()
        if capture {
            p.standardOutput = pipe
            p.standardError = Pipe()
        }
        do {
            try p.run()
        } catch {
            return nil
        }
        if capture {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return String(data: data, encoding: .utf8)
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
