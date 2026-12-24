import CryptoKit
import Foundation

package struct Download: Sendable {
    package enum Failure: Error, Equatable { case damaged, redirected }

    private let session: URLSession, silence: TimeInterval

    package init(session: URLSession = .shared, silence: TimeInterval = 30) { (self.session, self.silence) = (session, silence) }

    package func fetch(
        _ source: URL, to place: URL, bytes: Int, sha256: String, mayFollow: @escaping @Sendable (URL) -> Bool = { _ in true }, progress: @escaping @Sendable (Int) -> Void
    ) async throws {
        let part = place.appendingPathExtension("part"), files = FileManager.default
        try files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !files.fileExists(atPath: part.path) { files.createFile(atPath: part.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: part)
        defer { try? handle.close() }
        var have = Int(try handle.seekToEnd())
        if have > bytes { try handle.truncate(atOffset: 0); have = 0 }

        do {
            if have < bytes {
                var request = URLRequest(url: source, timeoutInterval: silence)
                if have > 0 { request.setValue("bytes=\(have)-", forHTTPHeaderField: "Range") }
                let writer = Writer(handle: handle, have: have, bytes: bytes, mayFollow: mayFollow, progress: progress)
                let task = session.dataTask(with: request)
                task.delegate = writer
                try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { writer.done = $0; task.resume() }
                } onCancel: { task.cancel() }
            }
            guard Self.checksum(part) == sha256 else { throw Failure.damaged }
        } catch Failure.damaged {
            try? files.removeItem(at: part)
            throw Failure.damaged
        }
        try? files.removeItem(at: place)
        try files.moveItem(at: part, to: place)
    }

    package static func checksum(_ file: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try? handle.read(upToCount: 4 << 20), !data.isEmpty { hash.update(data: data) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private final class Writer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        var done: CheckedContinuation<Void, Error>?
        private let handle: FileHandle, bytes: Int
        private var have: Int
        private let mayFollow: @Sendable (URL) -> Bool, progress: @Sendable (Int) -> Void
        private var failure: Error?

        init(handle: FileHandle, have: Int, bytes: Int, mayFollow: @escaping @Sendable (URL) -> Bool, progress: @escaping @Sendable (Int) -> Void) {
            (self.handle, self.have, self.bytes, self.mayFollow, self.progress) = (handle, have, bytes, mayFollow, progress)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            if let next = request.url, mayFollow(next) { return request }
            failure = Failure.redirected
            task.cancel()
            return nil
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
            switch (response as? HTTPURLResponse)?.statusCode {
            case 206: return .allow
            case 200:
                do { try handle.truncate(atOffset: 0); have = 0; return .allow } catch { failure = error; return .cancel }
            default:
                failure = failure ?? URLError(.badServerResponse)
                return .cancel
            }
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            do {
                guard have + data.count <= bytes else { throw Failure.damaged }
                try handle.write(contentsOf: data)
                have += data.count
                progress(have)
            } catch {
                failure = error
                dataTask.cancel()
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error = failure ?? error ?? (have < bytes ? URLError(.networkConnectionLost) : nil) { done?.resume(throwing: error) } else { done?.resume() }
            done = nil
        }
    }
}

extension Error {
    package var isDiskFull: Bool { (self as? CocoaError)?.code == .fileWriteOutOfSpace || (self as? POSIXError)?.code == .ENOSPC }
}
