import Foundation
import Testing
@testable import SamanthaCore
@testable import SamanthaUpdate

@Suite struct PlaceTests {
    private func onDisk(_ format: String, test: (Sandbox, URL) async throws -> Void) async throws {
        let box = try await Sandbox(), disk = box.folder.appending(path: "disk", directoryHint: .isDirectory), file = box.folder.appending(path: "disk.dmg")
        defer { box.remove() }
        try FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        try await Sandbox.run("/usr/bin/hdiutil", "create", "-quiet", "-size", "12m", "-fs", format, "-volname", "Small", file.path)
        try await Sandbox.run("/usr/bin/hdiutil", "attach", file.path, "-readwrite", "-nobrowse", "-noautoopen", "-owners", "on", "-mountpoint", disk.path)
        let result: Result<Void, any Error>
        do { result = .success(try await test(box, disk)) } catch { result = .failure(error) }
        await DiskImage.close(disk)
        try result.get()
    }

    private func installed(_ place: URL) -> InstalledApp {
        InstalledApp(place: place, identifier: Sandbox.identifier, version: "1.0.0", requirement: Sandbox.requirement("identifier \"\(Sandbox.identifier)\""))
    }

    @Test func aFolderOutsideApplicationsIsFine() async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        #expect(throws: Never.self) { try box.installed().checkPlace() }
    }

    @Test func anAppOpenedFromItsDiskImageIsAskedToMove() async throws {
        let box = try await Sandbox(), opening = box.folder.appending(path: "opened", directoryHint: .isDirectory), file = box.folder.appending(path: "release.dmg")
        defer { box.remove() }
        try await box.image().write(to: file)
        try FileManager.default.createDirectory(at: opening, withIntermediateDirectories: true)
        try await Sandbox.run("/usr/bin/hdiutil", "attach", file.path, "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", opening.path)
        #expect(throws: Refusal.readOnlyPlace) { try installed(opening.appending(path: "Samantha.app")).checkPlace() }
        await DiskImage.close(opening)
        #expect(try FileManager.default.contentsOfDirectory(atPath: opening.path).isEmpty)
    }

    @Test(arguments: ["Applications", "Applications/Samantha.app"]) func aPlaceTheAccountCannotChangeIsLeftAlone(path: String) async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: box.folder.appending(path: path).path)
        let image = try await box.image()
        await #expect(throws: Refusal.notAllowed) { try await box.prepare(image) }
        #expect(box.isClean)
    }

    @Test func aDiskThatCannotExchangeIsLeftAlone() async throws {
        try await onDisk("HFS+") { _, disk in
            let place = disk.appending(path: "Samantha.app")
            try await Sandbox.make(place, version: "1.0.0")
            #expect(throws: Refusal.cannotSwap) { try installed(place).checkPlace() }
        }
    }

    @Test(arguments: [false, true]) func aFullDiskEndsTheUpdateAndChangesNothing(hasRoomForTheDownload: Bool) async throws {
        try await onDisk("APFS") { box, disk in
            let place = disk.appending(path: "Samantha.app"), content = box.folder.appending(path: "big", directoryHint: .isDirectory), packed = box.folder.appending(path: "packed.dmg")
            try await Sandbox.make(place, version: "1.0.0")
            try await Sandbox.make(content.appending(path: "Samantha.app"), version: "2.0.0") { try Data(repeating: 97, count: 30_000_000).write(to: $0.appending(path: "Resources/big")) }
            _ = try await Sandbox.image(of: content, megabytes: 40)
            try await Sandbox.run("/usr/bin/hdiutil", "convert", content.appendingPathExtension("dmg").path, "-quiet", "-format", hasRoomForTheDownload ? "ULFO" : "UDRO", "-o", packed.path)
            let image = try Data(contentsOf: packed)
            await #expect(throws: Refusal.diskFull) { try await box.prepare(image, for: installed(place)) }
            #expect(SignedApp(place)?.version == "1.0.0" && !FileManager.default.fileExists(atPath: Stage.folder(beside: place).path))
        }
    }

    @Test func aCopyBuiltOnThisMacCannotUpdateItself() async throws {
        let box = try await Sandbox(), own = box.folder.appending(path: "Own.app")
        defer { box.remove() }
        try await Sandbox.make(own, version: "1.0.0", identifier: Samantha.identifier)
        #expect(throws: Refusal.builtHere) { try InstalledApp.at(own, publishedBy: InstalledApp.publisher) }
        #expect(throws: Refusal.builtHere) { try InstalledApp.running() }
    }

    @Test func aSignedAppTellsItsNameItsVersionAndWhatItsUpdatesMustMeet() async throws {
        let place = URL(filePath: "/System/Applications/Calculator.app"), calculator = try InstalledApp.at(place, publishedBy: "anchor apple")
        #expect(calculator.identifier == "com.apple.calculator" && calculator.place.lastPathComponent == "Calculator.app")
        await #expect(throws: Never.self) { try await calculator.accept(place, as: AppVersion(calculator.version)!) }
        await #expect(throws: Refusal.notHers) { try await calculator.accept(URL(filePath: "/System/Applications/Chess.app"), as: AppVersion(calculator.version)!) }
    }

    @Test func everyReasonIsOneShortLine() {
        let reasons: [Refusal] = [
            .notNewer, .noImage, .stopped, .notSent, .wrongFile, .diskFull, .cannotOpen, .notHers, .wrongVersion, .builtHere, .readOnlyPlace, .notAllowed, .cannotSwap,
            .alreadyUpdating, .replaced, .cancelled, .didNotStart("2.0.0", back: "1.0.0"), .notPutBack("2.0.0"),
        ]
        #expect(Set(reasons.map(\.explained)).count == reasons.count && reasons.allSatisfy { $0.explained.count <= 75 })
        #expect(reasons.filter(\.mayPass) == [.stopped, .notSent])
        #expect(Refusal(CancellationError()) == .cancelled && Refusal(URLError(.cancelled)) == .cancelled && Refusal(URLError(.timedOut)) == .stopped)
        #expect(Refusal(CocoaError(.fileWriteNoPermission)) == .notAllowed && Refusal(POSIXError(.ENOSPC)) == .diskFull)
    }
}
