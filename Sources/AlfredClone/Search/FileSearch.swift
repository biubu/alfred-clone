import Foundation

final class FileSearch {
    private var process: Process?
    private let lock = NSLock()
    private var generation = 0

    func cancel() {
        lock.lock()
        let p = process
        process = nil
        generation += 1
        lock.unlock()
        if let p, p.isRunning { p.terminate() }
    }

    func search(_ query: String, limit: Int, completion: @escaping ([String]) -> Void) {
        cancel()

        let escaped = query
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let predicate = "kMDItemFSName == \"*\(escaped)*\"cd"

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        p.arguments = ["-onlyin", NSHomeDirectory(), predicate]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice

        lock.lock()
        process = p
        generation += 1
        let gen = generation
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                try p.run()
            } catch {
                return
            }

            let timeoutWork = DispatchWorkItem {
                if p.isRunning { p.terminate() }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 4, execute: timeoutWork)

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            timeoutWork.cancel()

            guard let self else { return }
            var paths = String(data: data, encoding: .utf8)?
                .split(separator: "\n")
                .map(String.init) ?? []

            paths = paths.filter { path in
                guard !path.isEmpty else { return false }
                let name = (path as NSString).lastPathComponent
                if name.hasPrefix(".") { return false }
                if path.contains("/AlfredClone/") { return false }
                if path.hasPrefix("/Library/") { return false }
                return true
            }

            // Prefer shallow paths, de-duplicate.
            paths.sort { $0.count < $1.count }
            var seen = Set<String>()
            var unique: [String] = []
            for path in paths where !seen.contains(path) {
                seen.insert(path)
                unique.append(path)
                if unique.count >= limit { break }
            }

            DispatchQueue.main.async {
                self.lock.lock()
                let isCurrent = self.generation == gen
                self.lock.unlock()
                guard isCurrent else { return }
                completion(unique)
            }
        }
    }
}
