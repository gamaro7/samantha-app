import CryptoKit
import Foundation
import SamanthaTesting
import Synchronization
import Testing
@testable import SamanthaCore

@Suite struct DownloadTests {
    private let content = Data((0..<4_000).map { UInt8(truncatingIfNeeded: $0 * 7) })
    private let place = URL.temporaryDirectory.appending(path: "samantha-download-\(UUID().uuidString)/file")
    private let source = URL(string: "https://example.com/file")!

    private var part: Data? { try? Data(contentsOf: place.appendingPathExtension("part")) }

    private func fetch(_ session: URLSession, mayFollow: @escaping @Sendable (URL) -> Bool = { _ in true }) async throws {
        let sum = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        try await Download(session: session, silence: 600).fetch(source, to: place, bytes: content.count, sha256: sum, mayFollow: mayFollow) { _ in }
    }

    private func cleaned(_ test: () async throws -> Void) async rethrows {
        defer { try? FileManager.default.removeItem(at: place.deletingLastPathComponent()) }
        try await test()
    }

    @Test func aWholeFileArrivesUnderItsName() async throws {
        try await cleaned {
            try await fetch(FakeServer.session(.init(body: [content.prefix(1_000), content.dropFirst(1_000)])))
            #expect(try Data(contentsOf: place) == content && part == nil)
        }
    }

    @Test(arguments: [true, false]) func aCutOffDownloadGoesOnFromWhereItStopped(saysSo: Bool) async throws {
        try await cleaned {
            let content = content, asked = Mutex<[String?]>([])
            let hasArrived: @Sendable () -> Bool = { part?.count == 1_000 }
            let session = FakeServer.session { request in
                let range = request.value(forHTTPHeaderField: "Range")
                asked.withLock { $0.append(range) }
                return range == nil ? .init(body: [content.prefix(1_000)], cutWhen: saysSo ? hasArrived : nil) : .init(status: 206, body: [content.dropFirst(1_000)])
            }
            await #expect { try await fetch(session) } throws: { ($0 as? URLError)?.code == .networkConnectionLost }
            #expect(part == content.prefix(1_000) && !FileManager.default.fileExists(atPath: place.path))
            try await fetch(session)
            #expect(try Data(contentsOf: place) == content && asked.withLock { $0 } == [nil, "bytes=1000-"])
        }
    }

    @Test func aChangedFileIsThrownAway() async {
        await cleaned {
            var changed = content
            changed[2_000] ^= 1
            await #expect(throws: Download.Failure.damaged) { try await fetch(FakeServer.session(.init(body: [changed]))) }
            #expect(part == nil && !FileManager.default.fileExists(atPath: place.path))
        }
    }

    @Test func aFileLongerThanAnnouncedIsStoppedAtOnce() async {
        await cleaned {
            await #expect(throws: Download.Failure.damaged) { try await fetch(FakeServer.session(.init(body: [content, Data(count: 1)]))) }
            #expect(part == nil)
        }
    }

    @Test func onlyAnAllowedRedirectIsFollowed() async throws {
        try await cleaned {
            let content = content, asked = Mutex<[String]>([])
            func session(to next: String) -> URLSession {
                FakeServer.session { request in
                    asked.withLock { $0.append(request.url!.host()!) }
                    return request.url!.host() == "example.com" ? .init(status: 302, headers: ["Location": next]) : .init(body: [content])
                }
            }
            await #expect(throws: Download.Failure.redirected) { try await fetch(session(to: "https://example.org/file")) { $0.host() == "files.example.com" } }
            #expect(asked.withLock { $0 } == ["example.com"])
            try await fetch(session(to: "https://files.example.com/file")) { $0.host() == "files.example.com" }
            #expect(try Data(contentsOf: place) == content)
        }
    }

    @Test func anErrorPageIsNotKept() async {
        await cleaned {
            await #expect { try await fetch(FakeServer.session(.init(status: 404, chunks: ["Not here"]))) } throws: { ($0 as? URLError)?.code == .badServerResponse }
            #expect(part?.isEmpty == true)
        }
    }

    @Test func aFullDiskIsRecognised() {
        #expect(CocoaError(.fileWriteOutOfSpace).isDiskFull && POSIXError(.ENOSPC).isDiskFull && !CocoaError(.fileWriteNoPermission).isDiskFull)
    }
}
