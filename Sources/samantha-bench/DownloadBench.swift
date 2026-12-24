import Foundation
import SamanthaCore
import SamanthaSpeech
import Synchronization

enum DownloadBench {
    static func run(_ options: Options) async throws {
        let root = URL.temporaryDirectory.appending(path: "samantha-downloads-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = ModelFolder.kokoroVocoder
        let total = folder.files.reduce(0) { $0 + $1.bytes }
        let largest = folder.files.max { $0.bytes < $1.bytes }!
        let place = root.appending(path: folder.name).appending(path: largest.path), part = place.appendingPathExtension("part")
        @Sendable func size(_ url: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0 }
        func download(_ session: URLSession = .shared, deep: Bool = false, room: Int = ModelStore.roomNeeded, _ progress: @escaping @Sendable (Int) -> Void = { _ in }) async throws {
            try await ModelStore.download([folder], to: root, deep: deep, with: Download(session: session), room: room) { progress($0.done) }
        }

        do {
            try await download(room: .max / 2)
            report("A full disk is noticed before anything is fetched", false, "no error")
        } catch { report("A full disk is noticed before anything is fetched", size(root.appending(path: folder.name)) == 0, "\(error)") }

        let offline = URLSessionConfiguration.ephemeral
        offline.connectionProxyDictionary = ["HTTPSEnable": 1, "HTTPSProxy": "127.0.0.1", "HTTPSPort": 9]
        do {
            try await download(URLSession(configuration: offline))
            report("Offline, it stops with an error", false, "no error")
        } catch { report("Offline, it stops with an error", !(error is ModelStore.Failure) && size(place) == 0, "\((error as NSError).domain) \((error as NSError).code)") }

        let cut = Mutex<Task<Void, Error>?>(nil)
        let task = Task {
            try await Task.sleep(for: .milliseconds(50))
            try await download { _ in if size(part) > largest.bytes / 2 { cut.withLock { $0?.cancel() } } }
        }
        cut.withLock { $0 = task }
        let wasCut = await task.result
        let kept = size(part)
        var isError = false
        if case .failure = wasCut { isError = true }
        report("Cut off, it keeps what it has", isError && kept > 0 && size(place) == 0, "\(kept) of \(largest.bytes) bytes")

        let fetched = Mutex<[Int]>([])
        try await download { done in fetched.withLock { $0.append(done) } }
        let left = folder.missing(in: root, deep: true).count, resumed = fetched.withLock { $0.contains { $0 >= kept } && !$0.contains { $0 > 0 && $0 < kept } }
        report("It goes on from there, and every checksum is right", left == 0 && resumed, "\(total) bytes in all, \(left) files wrong")

        var data = try Data(contentsOf: place)
        data[data.count / 2] ^= 0xFF
        try data.write(to: place)
        let wrong = folder.missing(in: root, deep: true).map(\.path)
        let refetched = Mutex(0)
        try await download(deep: true) { done in refetched.withLock { $0 = max($0, done) } }
        report("Only a damaged file is fetched again", wrong == [largest.path] && refetched.withLock { $0 } == largest.bytes && folder.missing(in: root, deep: true).isEmpty, "\(wrong.count) file")

        guard options.string("all", "") == "true" else { return }
        let everything = root.appending(path: "everything", directoryHint: .isDirectory), start = ContinuousClock.now
        let bytes = Mutex(0)
        try await ModelStore.download(ModelStore.folders, to: everything, deep: true, with: Download()) { step in bytes.withLock { $0 = step.total } }
        let wrongFiles = ModelStore.folders.flatMap { $0.missing(in: everything, deep: true) }.count
        report(
            "Every model a new Mac needs is there to fetch, with every checksum right", wrongFiles == 0,
            String(format: "%d MB in %.0f s, %d files wrong", bytes.withLock { $0 } / 1_000_000, (ContinuousClock.now - start).milliseconds / 1_000, wrongFiles))
    }
}
