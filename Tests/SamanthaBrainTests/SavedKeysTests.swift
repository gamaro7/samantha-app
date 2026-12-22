import CryptoKit
import Foundation
import SamanthaTesting
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private final class MemorySettings: UserDefaults {
    private var values: [String: Any] = [:]
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func object(forKey key: String) -> Any? { values[key] }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func removeObject(forKey key: String) { values[key] = nil }
}

@Suite struct SavedKeysTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-keys-\(UUID().uuidString)", directoryHint: .isDirectory)
    private func keys(_ settings: UserDefaults) -> SavedKeys { SavedKeys(settings: settings, sealer: Sealer(file: folder.appending(path: "Seal"), chip: .software), folder: folder) }

    @Test func aKeyIsSealedForItsOwnAI() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = try #require(MemorySettings(suiteName: nil)), saved = keys(settings), deepSeek = Connection(.deepSeek)
        try saved.save("sk-not-a-real-one", for: deepSeek)
        let stored = try #require(settings.data(forKey: deepSeek.keyAccount))
        #expect(!String(decoding: stored, as: UTF8.self).contains("sk-"))
        #expect(saved.key(for: deepSeek) == "sk-not-a-real-one")
        #expect(saved.key(for: Connection(.openAI)) == nil)
        settings.set(stored, forKey: Connection(.openAI).keyAccount)
        #expect(saved.key(for: Connection(.openAI)) == nil, "A sealed key moved to another AI opens for none")
        saved.forget(deepSeek)
        #expect(settings.data(forKey: deepSeek.keyAccount) == nil)
    }

    @Test func keysSealedTheOldWayAreConvertedOnce() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = try #require(MemorySettings(suiteName: nil)), saved = keys(settings)
        let old = SymmetricKey(size: .bits256), scrambler = folder.appending(path: "Scrambler")
        try OwnFile.save(old.withUnsafeBytes { Data($0) }, to: scrambler)
        let claude = Connection(.claude), deepSeek = Connection(.deepSeek), openAI = Connection(.openAI)
        for (connection, key) in [(claude, "sk-ant-old"), (deepSeek, "sk-old")] {
            settings.set(try AES.GCM.seal(Data(key.utf8), using: old, authenticating: Data(connection.keyAccount.utf8)).combined!, forKey: connection.keyAccount)
        }
        try saved.save("sk-new", for: openAI)
        settings.set(Data("damaged".utf8), forKey: Connection(.local).keyAccount)
        #expect(saved.key(for: claude) == nil, "The old way is no longer read")

        saved.convert()
        #expect(saved.key(for: claude) == "sk-ant-old")
        #expect(saved.key(for: deepSeek) == "sk-old")
        #expect(saved.key(for: openAI) == "sk-new", "A key sealed the new way is left as it is")
        #expect(settings.data(forKey: Connection(.local).keyAccount) == Data("damaged".utf8))
        #expect(!FileManager.default.fileExists(atPath: scrambler.path(percentEncoded: false)))
        saved.convert()
        #expect(saved.key(for: claude) == "sk-ant-old")
    }

    @Test func withoutAChipOldKeysStayAsTheyWere() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = try #require(MemorySettings(suiteName: nil))
        let saved = SavedKeys(settings: settings, sealer: Sealer(file: folder.appending(path: "Seal"), chip: .missing), folder: folder)
        let old = SymmetricKey(size: .bits256), scrambler = folder.appending(path: "Scrambler"), claude = Connection(.claude)
        try OwnFile.save(old.withUnsafeBytes { Data($0) }, to: scrambler)
        let sealed = try AES.GCM.seal(Data("sk-ant-old".utf8), using: old, authenticating: Data(claude.keyAccount.utf8)).combined!
        settings.set(sealed, forKey: claude.keyAccount)
        saved.convert()
        #expect(settings.data(forKey: claude.keyAccount) == sealed)
        #expect(FileManager.default.fileExists(atPath: scrambler.path(percentEncoded: false)))
        #expect(throws: Sealer.Problem.noChip) { try saved.save("sk-new", for: claude) }
    }
}
