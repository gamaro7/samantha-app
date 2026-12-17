import Foundation
import SamanthaCore
import Synchronization

/// Runs a command the user has read and said yes to, in their home folder.
enum Shell {
    private static let kept = 4_000

    /// What it printed, or the end of that.
    static func run(_ command: String, within limit: Duration = .seconds(60)) async throws -> String {
        let shell = Process(), pipe = Pipe(), printed = Mutex(Data())
        (shell.executableURL, shell.arguments) = (URL(filePath: "/bin/zsh"), ["-lc", command])
        (shell.currentDirectoryURL, shell.standardInput) = (.homeDirectory, FileHandle.nullDevice)
        (shell.standardOutput, shell.standardError) = (pipe, pipe)
        let (ended, finish) = AsyncStream.makeStream(of: Void.self)
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let new = handle.availableData
            // Something it left running in the background may keep the pipe open, so the end of the shell counts too.
            if new.isEmpty { handle.readabilityHandler = nil }
            printed.withLock { $0.append(new); if $0.count > 4 * kept { $0.removeFirst($0.count - 4 * kept) } }
        }
        shell.terminationHandler = { _ in finish.finish() }
        defer { pipe.fileHandleForReading.readabilityHandler = nil }
        do { try shell.run() } catch { throw Problem("The command couldn't be started.") }
        let pid = shell.processIdentifier
        let timer = Task {
            try await Task.sleep(for: limit)
            stop(pid)
        }
        defer { timer.cancel() }
        await withTaskCancellationHandler { for await _ in ended {} } onCancel: { stop(pid) }
        try Task.checkCancellation()
        // The last lines may still be on their way.
        try? await Task.sleep(for: .milliseconds(50))
        let text = printed.withLock { String(decoding: $0, as: UTF8.self) }.trimmingCharacters(in: .whitespacesAndNewlines)
        let end = text.count > kept ? "…" + text.suffix(kept) : text
        if shell.terminationReason == .uncaughtSignal { throw Problem("The command was stopped. It printed: \(end)") }
        return (shell.terminationStatus == 0 ? "" : "It failed with code \(shell.terminationStatus).\n") + (end.isEmpty ? "It printed nothing." : end)
    }

    /// The shell and everything it started.
    private static func stop(_ pid: pid_t) {
        for child in children(of: pid) { stop(child) }
        kill(pid, SIGTERM)
    }

    private static func children(of pid: pid_t) -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: 256)
        let count = proc_listchildpids(pid, &pids, Int32(MemoryLayout<pid_t>.size * pids.count))
        return count > 0 ? pids.prefix(Int(count)).filter { $0 > 0 } : []
    }
}
