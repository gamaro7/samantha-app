import CryptoKit
import Foundation
import SamanthaCore

public struct SavedKeys {
    private let settings: UserDefaults, scrambler: URL

    public init(settings: UserDefaults, folder: URL = Samantha.folder) {
        (self.settings, scrambler) = (settings, folder.appending(path: "Scrambler"))
    }

    public func key(for connection: Connection) -> String? {
        guard let sealed = settings.data(forKey: connection.keyAccount), let secret = existing() else { return nil }
        let box = try? AES.GCM.SealedBox(combined: sealed)
        return box.flatMap { try? AES.GCM.open($0, using: secret, authenticating: Data(connection.keyAccount.utf8)) }.flatMap { String(data: $0, encoding: .utf8) }
    }

    public func brain(for connection: Connection) -> any Brain { connection.brain(key: key(for: connection)) }

    public func save(_ key: String, for connection: Connection) throws {
        let secret = try existing() ?? made()
        let sealed = try AES.GCM.seal(Data(key.utf8), using: secret, authenticating: Data(connection.keyAccount.utf8))
        settings.set(sealed.combined!, forKey: connection.keyAccount)
    }

    public func forget(_ connection: Connection) { settings.removeObject(forKey: connection.keyAccount) }

    private func existing() -> SymmetricKey? {
        guard let bytes = try? Data(contentsOf: scrambler), bytes.count == 32 else { return nil }
        return SymmetricKey(data: bytes)
    }

    private func made() throws -> SymmetricKey {
        let secret = SymmetricKey(size: .bits256)
        try OwnFile.save(secret.withUnsafeBytes { Data($0) }, to: scrambler)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var file = scrambler
        do { try file.setResourceValues(values) } catch {
            try? FileManager.default.removeItem(at: scrambler)
            throw error
        }
        return secret
    }
}
