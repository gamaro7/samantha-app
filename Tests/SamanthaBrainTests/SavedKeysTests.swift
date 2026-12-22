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
    private func keys(_ settings: UserDefaults) -> SavedKeys { SavedKeys(settings: settings, sealer: Sealer(file: folder.appending(path: "Seal"), chip: .software)) }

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

    @Test func withoutAChipNoKeyIsSaved() throws {
        let settings = try #require(MemorySettings(suiteName: nil)), claude = Connection(.claude)
        let saved = SavedKeys(settings: settings, sealer: Sealer(file: folder.appending(path: "Seal"), chip: .missing))
        #expect(throws: Sealer.Problem.noChip) { try saved.save("sk-new", for: claude) }
        #expect(settings.data(forKey: claude.keyAccount) == nil)
    }
}
