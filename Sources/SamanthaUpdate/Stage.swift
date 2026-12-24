import Foundation
import SamanthaCore

final class Stage: Sendable {
    static let longestRelease = Duration.seconds(1)
    private static let mostTries = 5, noteName = "version", signName = "started"

    let folder: URL, place: URL
    private let lock: Int32

    var app: URL { folder.appending(path: place.lastPathComponent) }
    var image: URL { folder.appending(path: Release.imageName) }
    var opening: URL { folder.appending(path: "image") }

    private init(_ place: URL, _ lock: Int32) { (folder, self.place, self.lock) = (Self.folder(beside: place), place, lock) }

    deinit { close(lock) }

    static func folder(beside place: URL) -> URL {
        place.deletingLastPathComponent().appending(path: ".\(place.deletingPathExtension().lastPathComponent)-update", directoryHint: .isDirectory)
    }

    static func make(beside place: URL, within limit: Duration = longestRelease) async throws -> Stage {
        guard mkdir(folder(beside: place).path, 0o700) == 0 || errno == EEXIST else { throw errno == ENOSPC ? Refusal.diskFull : .notAllowed }
        guard let stage = await held(beside: place, within: limit) else {
            try Task.checkCancellation()
            throw Refusal.alreadyUpdating
        }
        await stage.empty()
        return stage
    }

    private static func held(beside place: URL, within limit: Duration = longestRelease) async -> Stage? {
        let folder = folder(beside: place), end = ContinuousClock.now + limit
        while true {
            let lock = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard lock >= 0 else { return nil }
            let stage = Stage(place, lock)
            if flock(lock, LOCK_EX | LOCK_NB) == 0 { return stage.isInPlace ? stage : nil }
            guard errno == EWOULDBLOCK, .now < end, (try? await Task.sleep(for: .milliseconds(10))) != nil else { return nil }
        }
    }

    private var isInPlace: Bool {
        var held = stat(), named = stat()
        return fstat(lock, &held) == 0 && lstat(folder.path, &named) == 0 && held.st_dev == named.st_dev && held.st_ino == named.st_ino && held.st_uid == getuid()
            && fchmod(lock, 0o700) == 0
    }

    private func empty() async {
        await DiskImage.close(opening)
        for item in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: item) }
    }

    func clear() async {
        await empty()
        rmdir(folder.path)
    }

    func exchange() throws {
        var tries = 0
        while renamex_np(app.path, place.path, UInt32(RENAME_SWAP)) != 0 {
            let why = errno
            tries += 1
            guard why == ENOENT, tries < Self.mostTries, isFreedByRenaming() else { throw why == EPERM || why == EACCES ? Refusal.notAllowed : .failed(String(cString: strerror(why))) }
        }
    }

    private func isFreedByRenaming() -> Bool {
        let aside = app.path + ".aside"
        return rename(app.path, aside) == 0 && rename(aside, app.path) == 0
    }

    func announce(_ version: String) throws {
        try OwnFile.save(Data(version.utf8), to: folder.appending(path: Self.noteName))
        guard sync_volume_np(folder.path, Int32(SYNC_VOLUME_FULLSYNC | SYNC_VOLUME_WAIT)) == 0 else { throw Refusal.failed(String(cString: strerror(errno))) }
    }

    func hasStarted(within limit: Duration) async -> Bool {
        let end = ContinuousClock.now + limit, sign = folder.appending(path: Self.signName).path
        while !FileManager.default.fileExists(atPath: sign) {
            guard .now < end, (try? await Task.sleep(for: .milliseconds(50))) != nil else { return false }
        }
        return true
    }

    static func finish(beside place: URL, version: String) async -> Bool {
        let folder = folder(beside: place), isNew = (try? String(contentsOf: folder.appending(path: noteName), encoding: .utf8)) == version
        if isNew { FileManager.default.createFile(atPath: folder.appending(path: signName).path, contents: nil) }
        await held(beside: place)?.clear()
        return isNew
    }
}
