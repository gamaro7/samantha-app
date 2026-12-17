import CryptoKit
import Foundation

/// One file of a model, fixed to an exact version and checksum.
package struct ModelFile: Sendable {
    package let path: String
    package let bytes: Int
    let sha256: String
}

/// Files that come from one folder of a repository at a fixed commit.
package struct ModelFolder: Sendable {
    package let name: String
    let source: URL
    package let files: [ModelFile]

    /// Each line of `table` holds a size, a SHA-256 and a path.
    init(name: String, repository: String, commit: String, path: String = "", table: String) {
        self.name = name
        source = URL(string: "https://huggingface.co/\(repository)/resolve/\(commit)/\(path)")!
        files = table.split(separator: "\n").map { line in
            let parts = line.split(separator: " ", maxSplits: 2)
            return ModelFile(path: String(parts[2]), bytes: Int(parts[0])!, sha256: String(parts[1]))
        }
    }

    /// Files that aren't there, or not whole. The size is enough on an ordinary start. `deep` also checks every
    /// checksum, for when a model won't load.
    package func missing(in root: URL, deep: Bool = false) -> [ModelFile] {
        let folder = root.appending(path: name)
        return files.filter { file in
            // Core ML compiles a package once and never reads it again, so the compiled copy stands in for it.
            if let end = file.path.range(of: ".mlpackage/") {
                let compiled = folder.appending(path: file.path[..<end.lowerBound] + ".mlmodelc/coremldata.bin")
                if FileManager.default.fileExists(atPath: compiled.path) { return false }
            }
            let place = folder.appending(path: file.path)
            let size = (try? FileManager.default.attributesOfItem(atPath: place.path)[.size] as? Int) ?? -1
            return size != file.bytes || (deep && Self.checksum(place) != file.sha256)
        }
    }

    static func checksum(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try? handle.read(upToCount: 4 << 20), !data.isEmpty { hash.update(data: data) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Fetches model files one at a time. What has arrived is kept in a `.part` file, so a download that was cut off
/// goes on from there, even after the app was closed.
package struct ModelDownload: Sendable {
    let session: URLSession

    package init(session: URLSession = .shared) { self.session = session }

    /// `progress` gets the number of bytes of this file that have arrived.
    func fetch(_ file: ModelFile, of folder: ModelFolder, to root: URL, progress: @escaping @Sendable (Int) -> Void) async throws {
        let place = root.appending(path: folder.name).appending(path: file.path)
        let part = place.appendingPathExtension("part")
        let files = FileManager.default
        try files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !files.fileExists(atPath: part.path) { files.createFile(atPath: part.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: part)
        defer { try? handle.close() }
        var have = Int(try handle.seekToEnd())
        if have > file.bytes { try handle.truncate(atOffset: 0); have = 0 }

        if have < file.bytes {
            var request = URLRequest(url: folder.source.appending(path: file.path), timeoutInterval: 30)
            if have > 0 { request.setValue("bytes=\(have)-", forHTTPHeaderField: "Range") }
            let writer = Writer(handle: handle, have: have, progress: progress)
            let task = session.dataTask(with: request)
            task.delegate = writer
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { writer.done = $0; task.resume() }
            } onCancel: { task.cancel() }
        }
        guard ModelFolder.checksum(part) == file.sha256 else {
            // Going on from a bad start would never end well.
            try? files.removeItem(at: part)
            throw ModelStore.Failure.corrupt(file.path)
        }
        try? files.removeItem(at: place)
        try files.moveItem(at: part, to: place)
    }

    private final class Writer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        // Set before the task starts, then used only on the session's own queue.
        var done: CheckedContinuation<Void, Error>?
        private let handle: FileHandle
        private var have: Int
        private let progress: @Sendable (Int) -> Void
        private var failure: Error?

        init(handle: FileHandle, have: Int, progress: @escaping @Sendable (Int) -> Void) {
            (self.handle, self.have, self.progress) = (handle, have, progress)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
            switch (response as? HTTPURLResponse)?.statusCode {
            case 206: return .allow
            case 200:
                // The server sent the whole file again.
                do { try handle.truncate(atOffset: 0); have = 0; return .allow } catch { failure = error; return .cancel }
            default:
                failure = URLError(.badServerResponse)
                return .cancel
            }
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            do {
                try handle.write(contentsOf: data)
                have += data.count
                progress(have)
            } catch {
                failure = error
                dataTask.cancel()
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error = failure ?? error { done?.resume(throwing: error) } else { done?.resume() }
            done = nil
        }
    }
}
