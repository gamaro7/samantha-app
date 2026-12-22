import CryptoKit
import Foundation
import SamanthaTesting
import Testing

@testable import SamanthaCore

@Suite struct SealerTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-seal-\(UUID().uuidString)", directoryHint: .isDirectory)
    private func sealer(_ name: String = "this", chip: Chip = .software) -> Sealer { Sealer(file: folder.appending(path: "\(name)/Seal"), chip: chip) }

    @Test func aSealedSecretOpensOnlyWithItsKeyAndLabel() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let mine = sealer(), secret = Data("sk-not-a-real-one".utf8)
        let sealed = try mine.seal(secret, for: "deepseek-api-key")
        for shown in [String(decoding: sealed, as: UTF8.self), sealed.base64EncodedString(), sealed.map { String(format: "%02x", $0) }.joined()] {
            #expect(!shown.contains("sk-") && !shown.contains("not-a"), "\(shown)")
        }
        #expect(mine.open(sealed, for: "deepseek-api-key") == secret)
        #expect(try mine.seal(secret, for: "deepseek-api-key") != sealed, "Each seal uses a new one-time key")
        #expect(mine.open(sealed, for: "openai-api-key") == nil, "Moved to another label, it opens for none")
        #expect(sealer("other").open(sealed, for: "deepseek-api-key") == nil, "Another key, as on another Mac, can't open it")
        #expect(mine.open(sealed.dropLast(), for: "deepseek-api-key") == nil)
        #expect(mine.open(sealed.prefix(40), for: "deepseek-api-key") == nil)
        var changed = sealed
        changed[changed.count - 1] ^= 1
        #expect(mine.open(changed, for: "deepseek-api-key") == nil)
    }

    @Test func theKeyFileStaysOnThisMacAndADamagedOneOpensNothing() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let mine = sealer(), sealed = try mine.seal(Data("secret".utf8), for: "label")
        let file = folder.appending(path: "this/Seal")
        #expect(try file.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.posixPermissions] as? Int == 0o600)
        let saved = try Data(contentsOf: file)
        #expect(try mine.seal(Data("more".utf8), for: "label").isEmpty == false)
        #expect(try Data(contentsOf: file) == saved, "One key, made once")
        try Data(count: 31).write(to: file)
        #expect(mine.open(sealed, for: "label") == nil)
        try FileManager.default.removeItem(at: file)
        #expect(mine.open(sealed, for: "label") == nil)
    }

    @Test func withoutAChipNothingIsSealed() {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(throws: Sealer.Problem.noChip) { try sealer(chip: .missing).seal(Data("secret".utf8), for: "label") }
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "this/Seal").path(percentEncoded: false)))
    }
}
