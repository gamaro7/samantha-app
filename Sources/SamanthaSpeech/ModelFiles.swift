import CryptoKit
import Foundation

/// One file of a model, fixed to an exact version and checksum.
struct ModelFile: Sendable {
    let path: String
    let bytes: Int
    let sha256: String
}

struct ModelFolder: Sendable {
    let name: String
    /// Where the files are served from, at a fixed commit.
    let source: URL
    let files: [ModelFile]

    struct Corrupt: Error { let path: String }

    /// Returns the folder with every file present and verified. Downloads only what is missing or wrong.
    func ensure(in root: URL) async throws -> URL {
        let folder = root.appending(path: name, directoryHint: .isDirectory)
        for file in files {
            let place = folder.appending(path: file.path)
            if Self.matches(place, file) { continue }
            let (temporary, response) = try await URLSession.shared.download(from: source.appending(path: file.path))
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            guard Self.matches(temporary, file) else { throw Corrupt(path: file.path) }
            try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: place)
            try FileManager.default.moveItem(at: temporary, to: place)
        }
        return folder
    }

    static func matches(_ url: URL, _ file: ModelFile) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        var hash = SHA256()
        var count = 0
        while let data = try? handle.read(upToCount: 4 << 20), !data.isEmpty {
            hash.update(data: data)
            count += data.count
        }
        return count == file.bytes && hash.finalize().map { String(format: "%02x", $0) }.joined() == file.sha256
    }
}
