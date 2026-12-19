import Testing
@testable import AlfredClone

@Suite("ProcessRunner")
struct ProcessRunnerTests {
    @Test func capturesStdoutAndStatus() {
        let result = ProcessRunner.run("/bin/echo", arguments: ["hello"])
        #expect(result?.status == 0)
        #expect(result?.stdout == "hello\n")
        #expect(result?.stderr == "")
    }

    @Test func capturesStderrOnFailure() {
        let result = ProcessRunner.run("/bin/sh", arguments: ["-c", "echo boom >&2; exit 3"])
        #expect(result?.status == 3)
        #expect(result?.stderr == "boom\n")
    }

    /// 回归测试：stderr 写满管道缓冲区（> 64KB）时不能死锁。
    @Test func largeStderrDoesNotDeadlock() {
        let script = "head -c 200000 /dev/zero | tr '\\0' 'x' >&2; printf done"
        let result = ProcessRunner.run("/bin/sh", arguments: ["-c", script])
        #expect(result?.status == 0)
        #expect(result?.stdout == "done")
        #expect(result?.stderr.count == 200_000)
    }

    @Test func environmentIsPassedThrough() {
        let result = ProcessRunner.run("/bin/sh",
                                       arguments: ["-c", "printf '%s' \"$WF_ARG\""],
                                       environment: ["WF_ARG": "参数 值"])
        #expect(result?.stdout == "参数 值")
    }

    @Test func missingExecutableReturnsNil() {
        #expect(ProcessRunner.run("/nonexistent/binary", arguments: []) == nil)
    }

    @Test func shellRunCapture() {
        #expect(Shell.run("/bin/echo", arguments: ["ok"], capture: true) == "ok\n")
    }
}
