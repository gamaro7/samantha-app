import CryptoKit
import Foundation
import SamanthaTesting
import Security
import Synchronization
import Testing
@testable import SamanthaCore
@testable import SamanthaUpdate

@Suite struct PrepareTests {
    private static let own = "identifier \"\(Sandbox.identifier)\""

    private func refused(_ reason: Refusal, as version: String = "2.0.0", demanding requirement: String = own, _ image: (Sandbox) async throws -> Data) async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        let image = try await image(box)
        await #expect(throws: reason) { try await box.prepare(image, as: version, for: box.installed(requirement: requirement)) }
        #expect(box.version == "1.0.0" && box.isClean)
    }

    @Test func aGoodReleaseIsReadyAndNothingHasChangedYet() async throws {
        let box = try await Sandbox(), steps = Mutex<[Updater.Step]>([])
        defer { box.remove() }
        let image = try await box.image()
        let ready = try await box.updater(serving: FakeServer.session(.init(body: [image]))).prepare(Sandbox.release(image)) { step in steps.withLock { $0.append(step) } }
        #expect(ready.version == "2.0.0" && box.version == "1.0.0" && SignedApp(ready.stage.app)?.version == "2.0.0")
        #expect(steps.withLock { $0 } == [.downloading(image.count, of: image.count), .checking])
        #expect(try FileManager.default.contentsOfDirectory(atPath: box.stage.path).sorted() == ["Samantha.app", "image"])
        #expect(getxattr(ready.stage.app.path, "com.apple.quarantine", nil, 0, 0, 0) == -1)
        await ready.discard()
        #expect(box.isClean)
    }

    @Test(arguments: ["1.0.0", "1.0", "0.9.9", "latest"]) func anOlderOrEqualVersionIsRefused(version: String) async throws {
        try await refused(.notNewer, as: version) { _ in Data([1]) }
    }

    @Test func anotherSignerIsRefused() async throws {
        try await refused(.notHers, demanding: InstalledApp.publisher.replacing(Samantha.identifier, with: Sandbox.identifier)) { try await $0.image() }
    }

    @Test func theSameNameWithAnotherCertificateIsRefused() async throws {
        let place = URL(filePath: "/System/Applications/Calculator.app"), calculator = try InstalledApp.at(place, publishedBy: "anchor apple")
        var facts: CFDictionary?, name: CFString?
        SecCodeCopySigningInformation(try #require(SignedApp(place)).code, SecCSFlags(rawValue: kSecCSSigningInformation), &facts)
        let leaf = try #require(((facts as? [String: Any])?[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first)
        SecCertificateCopyCommonName(leaf, &name)
        let version = try #require(AppVersion(calculator.version)), print = Insecure.SHA1.hash(data: SecCertificateCopyData(leaf) as Data).map { String(format: "%02x", $0) }.joined()
        func app(_ certificate: String) -> InstalledApp {
            let text = "identifier \"\(calculator.identifier)\" and certificate leaf[subject.CN] = \"\(name! as String)\" and certificate leaf = H\"\(certificate)\""
            return InstalledApp(place: place, identifier: calculator.identifier, version: "1", requirement: Sandbox.requirement(text))
        }
        await #expect(throws: Never.self) { try await app(print).accept(place, as: version) }
        await #expect(throws: Refusal.notHers) { try await app(InstalledApp.releaseCertificate).accept(place, as: version) }
    }

    @Test func anUnsignedAppIsRefused() async throws {
        try await refused(.notHers) { try await $0.image(afterSigning: { try await Sandbox.run("/usr/bin/codesign", "--remove-signature", $0.deletingLastPathComponent().path) }) }
    }

    @Test(arguments: ["Resources/words.txt", "Info.plist", "MacOS/Samantha", "MacOS/helper"]) func aFileChangedAfterSigningIsRefused(file: String) async throws {
        try await refused(.notHers) { box in
            try await box.image(afterSigning: { contents in
                let changed = contents.appending(path: file)
                var data = try Data(contentsOf: changed)
                data[data.count / 2] ^= 1
                try data.write(to: changed)
            })
        }
    }

    @Test(arguments: ["MacOS/extra", "Helpers/extra", "Resources/extra", "extra"]) func anExtraProgramInsideIsRefused(place: String) async throws {
        try await refused(.notHers) { box in
            try await box.image(afterSigning: { contents in
                let extra = contents.appending(path: place)
                try FileManager.default.createDirectory(at: extra.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: contents.appending(path: "MacOS/helper"), to: extra)
            })
        }
    }

    @Test func aHelperSignedAgainBySomeoneElseIsRefused() async throws {
        try await refused(.notHers) { box in
            try await box.image(afterSigning: { contents in
                let helper = contents.appending(path: "MacOS/helper")
                try FileManager.default.removeItem(at: helper)
                try FileManager.default.copyItem(atPath: "/usr/bin/false", toPath: helper.path)
                try await Sandbox.sign(helper, as: "helper")
            })
        }
    }

    @Test func aMissingHelperIsRefused() async throws {
        try await refused(.notHers) { try await $0.image(afterSigning: { try FileManager.default.removeItem(at: $0.appending(path: "MacOS/helper")) }) }
    }

    @Test func anotherIdentifierIsRefused() async throws {
        try await refused(.notHers) { try await $0.image(identifier: "app.other.test") }
        try await refused(.notHers, demanding: "always") { try await $0.image(identifier: "app.other.test") }
    }

    @Test(arguments: ["1.0.0", "1.9.9", "2.0.1", "strange"]) func aVersionOtherThanTheAnnouncedOneIsRefused(version: String) async throws {
        try await refused(.wrongVersion) { try await $0.image(version: version) }
    }

    @Test(arguments: ["/etc/hosts", "../../../../../outside", "Resources/../../../../outside", "../../Samantha.app/../../outside"]) func aLinkThatPointsOutsideIsRefused(target: String) async throws {
        try await refused(.notHers) { box in
            try await box.image(beforeSigning: { try FileManager.default.createSymbolicLink(atPath: $0.appending(path: "Resources/link").path, withDestinationPath: target) })
        }
    }

    @Test func aLinkThatStaysInsideIsFine() async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        let image = try await box.image(beforeSigning: { try FileManager.default.createSymbolicLink(atPath: $0.appending(path: "Resources/link").path, withDestinationPath: "words.txt") })
        await #expect(throws: Never.self) { try await box.prepare(image).discard() }
    }

    @Test func anImageWhoseAppIsALinkIsRefused() async throws {
        try await refused(.notHers) { box in
            let content = box.folder.appending(path: "link", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: content, withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(atPath: content.appending(path: "Samantha.app").path, withDestinationPath: box.place.path)
            return try await Sandbox.image(of: content)
        }
    }

    @Test func anImageWithoutHerOrThatIsNoImageIsRefused() async throws {
        try await refused(.cannotOpen) { _ in Data("not an image".utf8) }
        try await refused(.cannotOpen) { box in
            let content = box.folder.appending(path: "empty", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: content, withIntermediateDirectories: true)
            return try await Sandbox.image(of: content)
        }
    }

    @Test func aWrongDigestOrSizeIsRefused() async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        let image = try await box.image(), release = Sandbox.release(image)
        var changed = image
        changed[image.count / 2] ^= 1
        for served in [changed, image + [0]] {
            await #expect(throws: Refusal.wrongFile) { try await box.updater(serving: FakeServer.session(.init(body: [served]))).prepare(release) { _ in } }
            #expect(box.version == "1.0.0" && box.isClean)
        }
    }

    @Test func aReleaseWithoutACheckableFileIsRefused() async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        let release = Release(version: "2.0.0", page: URL(string: "https://github.com/someone/samantha/releases/tag/v2.0.0")!, image: nil)
        await #expect(throws: Refusal.noImage) { try await box.updater(serving: FakeServer.session(.init())).prepare(release) { _ in } }
    }

    @Test func anUnexpectedRedirectIsRefused() async throws {
        let box = try await Sandbox(), asked = Mutex<[String]>([])
        defer { box.remove() }
        let image = try await box.image()
        let session = FakeServer.session { request in
            asked.withLock { $0.append(request.url!.host()!) }
            return request.url!.host() == "github.com" ? .init(status: 302, headers: ["Location": "https://example.com/Samantha.dmg"]) : .init(body: [image])
        }
        await #expect(throws: Refusal.wrongFile) { try await box.updater(serving: session).prepare(Sandbox.release(image)) { _ in } }
        #expect(asked.withLock { $0 } == ["github.com"] && box.isClean)
    }

    @Test func aCutOffDownloadGoesOnTwiceAndThenSaysWhy() async throws {
        let box = try await Sandbox(), asked = Mutex(0)
        defer { box.remove() }
        let image = try await box.image(), third = image.count / 3, part = box.stage.appending(path: Release.imageName).appendingPathExtension("part")
        let mended = FakeServer.session { request in
            let turn = asked.withLock { $0 += 1; return $0 }
            let start = (request.value(forHTTPHeaderField: "Range")?.dropFirst(6).dropLast()).flatMap { Int($0) } ?? 0
            guard turn < 3 else { return .init(status: 206, body: [image[start...]]) }
            return .init(status: start == 0 ? 200 : 206, body: [image[start..<start + third]], cutWhen: { (try? Data(contentsOf: part))?.count == start + third })
        }
        try await box.updater(serving: mended).prepare(Sandbox.release(image)) { _ in }.discard()
        #expect(asked.withLock { $0 } == 3)

        asked.withLock { $0 = 0 }
        let dead = FakeServer.session { _ in asked.withLock { $0 += 1 }; return .init(body: [], cutWhen: { true }) }
        await #expect(throws: Refusal.stopped) { try await box.updater(serving: dead).prepare(Sandbox.release(image)) { _ in } }
        #expect(asked.withLock { $0 } == 3 && box.isClean)
    }

    @Test func anErrorOfGitHubIsNotTriedAgain() async throws {
        let box = try await Sandbox(), asked = Mutex(0)
        defer { box.remove() }
        let session = FakeServer.session { _ in asked.withLock { $0 += 1 }; return .init(status: 500) }
        await #expect(throws: Refusal.notSent) { try await box.updater(serving: session).prepare(Sandbox.release(Data([1]))) { _ in } }
        #expect(asked.withLock { $0 } == 1 && box.isClean)
    }

    @Test func twoUpdatesAtOnceAreOne() async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        let image = try await box.image(), first = try await box.prepare(image)
        await #expect(throws: Refusal.alreadyUpdating) { try await box.prepare(image) }
        #expect(SignedApp(first.stage.app)?.version == "2.0.0")
        await first.discard()
        await #expect(throws: Never.self) { try await box.prepare(image).discard() }
    }

    @Test func aLockThatIsJustBeingLetGoIsWaitedFor() async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        #expect(mkdir(box.stage.path, 0o700) == 0)
        let lock = open(box.stage.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        #expect(flock(lock, LOCK_EX | LOCK_NB) == 0)
        Thread.detachNewThread {
            usleep(100_000)
            close(lock)
        }
        await #expect(throws: Never.self) { try await Stage.make(beside: box.place, within: .seconds(60)).clear() }
        #expect(box.isClean)
    }

    @Test func aPlantedFolderIsNotUsed() async throws {
        let box = try await Sandbox(), elsewhere = box.folder.appending(path: "elsewhere", directoryHint: .isDirectory)
        defer { box.remove() }
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: elsewhere.appending(path: "file"))
        try FileManager.default.createSymbolicLink(at: box.stage, withDestinationURL: elsewhere)
        let image = try await box.image()
        await #expect(throws: Refusal.alreadyUpdating) { try await box.prepare(image) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: elsewhere.path) == ["file"])
    }
}
