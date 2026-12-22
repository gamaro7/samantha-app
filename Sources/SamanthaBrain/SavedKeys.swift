import CryptoKit
import Foundation
import SamanthaCore

public struct SavedKeys {
    private let settings: UserDefaults, sealer: Sealer, scrambler: URL

    public init(settings: UserDefaults, folder: URL = Samantha.folder) { self.init(settings: settings, sealer: Sealer(folder: folder), folder: folder) }

    package init(settings: UserDefaults, sealer: Sealer, folder: URL) {
        (self.settings, self.sealer, scrambler) = (settings, sealer, folder.appending(path: "Scrambler"))
    }

    public func key(for connection: Connection) -> String? {
        settings.data(forKey: connection.keyAccount).flatMap { sealer.open($0, for: connection.keyAccount) }.flatMap { String(data: $0, encoding: .utf8) }
    }

    public func brain(for connection: Connection) -> any Brain { connection.brain(key: key(for: connection)) }

    public func save(_ key: String, for connection: Connection) throws {
        settings.set(try sealer.seal(Data(key.utf8), for: connection.keyAccount), forKey: connection.keyAccount)
    }

    public func forget(_ connection: Connection) { settings.removeObject(forKey: connection.keyAccount) }

    public func convert() {
        guard let bytes = try? Data(contentsOf: scrambler), bytes.count == 32 else { return }
        let old = SymmetricKey(data: bytes)
        for account in Connection.Provider.allCases.map({ Connection($0).keyAccount }) {
            guard let sealed = settings.data(forKey: account), let box = try? AES.GCM.SealedBox(combined: sealed),
                let key = try? AES.GCM.open(box, using: old, authenticating: Data(account.utf8))
            else { continue }
            guard let resealed = try? sealer.seal(key, for: account) else { return }
            settings.set(resealed, forKey: account)
        }
        try? FileManager.default.removeItem(at: scrambler)
    }
}
