import Foundation
import Testing
@testable import SamanthaBrain

private final class MemorySettings: UserDefaults {
    private var values: [String: Any] = [:]
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func object(forKey key: String) -> Any? { values[key] }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func removeObject(forKey key: String) { values[key] = nil }
}

@Suite struct SavedKeysTests {
    @Test func aSavedKeyIsUselessWithoutThisMacsScrambler() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-keys-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = try #require(MemorySettings(suiteName: nil)), keys = SavedKeys(settings: settings, folder: folder.appending(path: "this"))
        let pasted = "sk-not-a-real-one", deepSeek = Connection(.deepSeek)
        try keys.save(pasted, for: deepSeek)
        let stored = try #require(settings.data(forKey: deepSeek.keyAccount))
        for shown in [String(decoding: stored, as: UTF8.self), stored.base64EncodedString(), stored.map { String(format: "%02x", $0) }.joined()] {
            #expect(!shown.contains("sk-") && !shown.contains("not-a"), "\(shown)")
        }
        #expect(keys.key(for: deepSeek) == pasted)
        #expect(keys.key(for: Connection(.openAI)) == nil)
        settings.set(stored, forKey: Connection(.openAI).keyAccount)
        #expect(keys.key(for: Connection(.openAI)) == nil, "A sealed key moved to another AI opens for none")

        let elsewhere = folder.appending(path: "elsewhere")
        try SavedKeys(settings: try #require(MemorySettings(suiteName: nil)), folder: elsewhere).save(pasted, for: deepSeek)
        #expect(SavedKeys(settings: settings, folder: elsewhere).key(for: deepSeek) == nil, "Another scrambler, like one made from the public code, can't open it")

        let scrambler = folder.appending(path: "this/Scrambler")
        #expect(try Data(contentsOf: scrambler).count == 32)
        #expect(try scrambler.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try FileManager.default.attributesOfItem(atPath: scrambler.path(percentEncoded: false))[.posixPermissions] as? Int == 0o600)
        try Data(count: 31).write(to: scrambler)
        #expect(keys.key(for: deepSeek) == nil, "A damaged scrambler opens nothing")
        try FileManager.default.removeItem(at: scrambler)
        #expect(keys.key(for: deepSeek) == nil, "Nor does a missing one")
        keys.forget(deepSeek)
        #expect(settings.data(forKey: deepSeek.keyAccount) == nil)
    }
}
