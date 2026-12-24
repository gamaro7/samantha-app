import CryptoKit
import Foundation
import Security
import SamanthaTesting
@testable import SamanthaCore
@testable import SamanthaUpdate

struct Sandbox {
    static let identifier = "app.samantha.test", repository = "someone/samantha"
    let folder = URL.temporaryDirectory.resolvingSymlinksInPath().appending(path: "samantha-update-\(UUID().uuidString)", directoryHint: .isDirectory)

    var applications: URL { folder.appending(path: "Applications", directoryHint: .isDirectory) }
    var place: URL { applications.appending(path: "Samantha.app") }
    var stage: URL { Stage.folder(beside: place) }

    init() async throws {
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
        try await Self.make(place, version: "1.0.0")
    }

    func remove() {
        for item in [applications, place] { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: item.path) }
        try? FileManager.default.removeItem(at: folder)
    }

    static func make(_ app: URL, version: String, identifier: String = identifier, change: (URL) async throws -> Void = { _ in }) async throws {
        let contents = app.appending(path: "Contents"), programs = contents.appending(path: "MacOS"), files = FileManager.default
        try files.createDirectory(at: programs, withIntermediateDirectories: true)
        try files.createDirectory(at: contents.appending(path: "Resources"), withIntermediateDirectories: true)
        for name in ["Samantha", "helper"] { try files.copyItem(atPath: "/usr/bin/true", toPath: programs.appending(path: name).path) }
        try Data("words".utf8).write(to: contents.appending(path: "Resources/words.txt"))
        let list = ["CFBundleIdentifier": identifier, "CFBundleExecutable": "Samantha", "CFBundlePackageType": "APPL", "CFBundleShortVersionString": version]
        try PropertyListSerialization.data(fromPropertyList: list, format: .xml, options: 0).write(to: contents.appending(path: "Info.plist"))
        try await change(contents)
        try await sign(programs.appending(path: "helper"), as: "helper")
        try await sign(app, as: identifier)
    }

    static func sign(_ code: URL, as identifier: String) async throws { try await run("/usr/bin/codesign", "--force", "--sign", "-", "--identifier", identifier, code.path) }

    static func run(_ tool: String, _ arguments: String...) async throws {
        struct Failed: Error { let command: String }
        let process = Process()
        (process.executableURL, process.arguments) = (URL(filePath: tool), arguments)
        (process.standardInput, process.standardOutput, process.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice, FileHandle.nullDevice)
        let status: Int32 = try await withCheckedThrowingContinuation { done in
            process.terminationHandler = { done.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { done.resume(throwing: error) }
        }
        guard status == 0 else { throw Failed(command: ([tool] + arguments).joined(separator: " ")) }
    }

    func image(version: String = "2.0.0", identifier: String = identifier, beforeSigning: (URL) async throws -> Void = { _ in }, afterSigning: (URL) async throws -> Void = { _ in }) async throws -> Data {
        let content = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory), app = content.appending(path: "Samantha.app")
        try await Self.make(app, version: version, identifier: identifier, change: beforeSigning)
        try FileManager.default.createSymbolicLink(atPath: content.appending(path: "Applications").path, withDestinationPath: "/Applications")
        try await afterSigning(app.appending(path: "Contents"))
        return try await Self.image(of: content)
    }

    private static let blank = Task { try await blank(megabytes: 4) }

    private static func blank(megabytes: Int) async throws -> Data {
        let file = URL.temporaryDirectory.appending(path: "samantha-blank-\(UUID().uuidString).dmg")
        defer { try? FileManager.default.removeItem(at: file) }
        try await run("/usr/bin/hdiutil", "create", "-quiet", "-size", "\(megabytes)m", "-fs", "HFS+", "-volname", "Samantha", file.path)
        return try Data(contentsOf: file)
    }

    static func image(of content: URL, megabytes: Int = 4) async throws -> Data {
        let file = content.appendingPathExtension("dmg"), open = content.appendingPathExtension("open")
        try await (megabytes == 4 ? blank.value : blank(megabytes: megabytes)).write(to: file)
        try FileManager.default.createDirectory(at: open, withIntermediateDirectories: true)
        try await run("/usr/bin/hdiutil", "attach", file.path, "-readwrite", "-nobrowse", "-noautoopen", "-mountpoint", open.path)
        try await run("/bin/cp", "-R", content.path + "/", open.path)
        await DiskImage.close(open)
        return try Data(contentsOf: file)
    }

    static func requirement(_ text: String) -> Data {
        var requirement: SecRequirement?, data: CFData?
        SecRequirementCreateWithString(text as CFString, [], &requirement)
        SecRequirementCopyData(requirement!, [], &data)
        return data! as Data
    }

    func installed(_ version: String = "1.0.0", requirement: String = "identifier \"\(identifier)\"") -> InstalledApp {
        InstalledApp(place: place, identifier: Self.identifier, version: version, requirement: Self.requirement(requirement))
    }

    static func release(_ image: Data, as version: String = "2.0.0") -> Release {
        let sum = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        return Release(
            version: version, page: URL(string: "https://github.com/\(repository)/releases/tag/v\(version)")!,
            image: .init(source: URL(string: "https://github.com/\(repository)/releases/download/v\(version)/Samantha.dmg")!, bytes: image.count, sha256: sum))
    }

    func updater(_ installed: InstalledApp? = nil, serving session: URLSession) -> Updater { Updater(installed ?? self.installed(), download: Download(session: session, silence: 600), pauses: [.zero, .zero], look: .milliseconds(20)) }

    func prepare(_ image: Data, as version: String = "2.0.0", for installed: InstalledApp? = nil) async throws(Refusal) -> Ready {
        try await updater(installed, serving: FakeServer.session(.init(body: [image]))).prepare(Self.release(image, as: version)) { _ in }
    }

    var version: String? { SignedApp(place)?.version }
    var isClean: Bool { (try? FileManager.default.contentsOfDirectory(atPath: applications.path)) == ["Samantha.app"] }
}
