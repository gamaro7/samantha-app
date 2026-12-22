import Foundation
import SamanthaCore
import SamanthaTesting
import Synchronization
import Testing

@testable import SamanthaRemote

@Suite final class MacPasswordTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-password-\(UUID().uuidString)", directoryHint: .isDirectory)
    deinit { try? FileManager.default.removeItem(at: folder) }
    private var file: URL { folder.appending(path: "MacPassword") }
    private var sealer: Sealer { Sealer(file: folder.appending(path: "Seal"), chip: .software) }

    private func password(_ check: @escaping @Sendable (String) -> MacPassword.Check) -> MacPassword { MacPassword(sealer: sealer, file: file, check: check) }

    @Test func onlyTheRightPasswordIsSavedAndItIsSealed() async throws {
        let password = password { $0 == "right one" ? .right : .wrong }
        await #expect(throws: MacPassword.Problem.wrong) { try await password.save("wrong one") }
        await #expect(throws: MacPassword.Problem.notSaved) { try await password.opened() }
        #expect(!password.isSaved)
        try await password.save("right one")
        #expect(password.isSaved)
        #expect(try await password.opened() == "right one")
        #expect(try Data(contentsOf: file).range(of: Data("right one".utf8)) == nil)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.posixPermissions] as? Int == 0o600)
        password.forget()
        #expect(!password.isSaved)
    }

    @Test func aPasswordChangedAtTheMacIsTriedOnceAndForgotten() async throws {
        let isChanged = Mutex(false), tries = Mutex(0)
        let password = password { _ in
            tries.withLock { $0 += 1 }
            return isChanged.withLock { $0 } ? .wrong : .right
        }
        try await password.save("old one")
        isChanged.withLock { $0 = true }
        await #expect(throws: MacPassword.Problem.changed) { try await password.opened() }
        await #expect(throws: MacPassword.Problem.notSaved) { try await password.opened() }
        #expect(tries.withLock { $0 } == 2)
    }

    @Test func aMacThatCantCheckKeepsThePasswordAndSaysWhy() async throws {
        let isDown = Mutex(false)
        let password = password { _ in isDown.withLock { $0 } ? .failed("The directory didn’t answer") : .right }
        try await password.save("right one")
        isDown.withLock { $0 = true }
        await #expect(throws: MacPassword.Problem.unchecked("The directory didn’t answer")) { try await password.opened() }
        await #expect(throws: MacPassword.Problem.unchecked("The directory didn’t answer")) { try await password.save("another") }
        #expect(password.isSaved)
    }

    @Test func aSealFromAnotherMacDoesNotOpen() async throws {
        try await password { _ in .right }.save("right one")
        let other = MacPassword(sealer: Sealer(file: folder.appending(path: "Other"), chip: .software), file: file, check: { _ in .right })
        await #expect(throws: MacPassword.Problem.cantOpen) { try await other.opened() }
    }
}
