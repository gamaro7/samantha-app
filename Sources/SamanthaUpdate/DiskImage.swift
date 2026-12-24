import Foundation
import SamanthaCore

enum DiskImage {
    static let appName = "Samantha.app"
    private static let mostTries = 5

    static func take(from image: URL, to place: URL, through opening: URL) async throws {
        try OwnFile.makeFolder(opening)
        guard await run("attach", image.path, "-readonly", "-nobrowse", "-noautoopen", "-stdinpass", "-mountpoint", opening.path) else { throw Refusal.cannotOpen }
        let copied = Result {
            let app = opening.appending(path: appName)
            guard FileManager.default.fileExists(atPath: app.path) else { throw Refusal.cannotOpen }
            try FileManager.default.copyItem(at: app, to: place)
        }
        await close(opening)
        try copied.get()
    }

    static func close(_ opening: URL) async {
        for _ in 0..<mostTries where isOpen(opening) {
            if await !run("detach", "-force", opening.path) { try? await Task.sleep(for: .milliseconds(200)) }
        }
    }

    static func isOpen(_ opening: URL) -> Bool {
        var inside = stat(), outside = stat()
        return lstat(opening.path, &inside) == 0 && lstat(opening.deletingLastPathComponent().path, &outside) == 0 && inside.st_dev != outside.st_dev
    }

    private static func run(_ arguments: String...) async -> Bool {
        let tool = Process()
        (tool.executableURL, tool.arguments) = (URL(filePath: "/usr/bin/hdiutil"), arguments)
        (tool.standardInput, tool.standardOutput, tool.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice, FileHandle.nullDevice)
        return await withCheckedContinuation { done in
            tool.terminationHandler = { done.resume(returning: $0.terminationStatus == 0) }
            do { try tool.run() } catch { done.resume(returning: false) }
        }
    }
}
