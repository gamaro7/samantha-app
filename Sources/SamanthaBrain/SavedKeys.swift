import Foundation
import SamanthaCore

public struct SavedKeys {
    private let settings: UserDefaults, sealer: Sealer

    public init(settings: UserDefaults, folder: URL = Samantha.folder) { self.init(settings: settings, sealer: Sealer(folder: folder)) }

    package init(settings: UserDefaults, sealer: Sealer) { (self.settings, self.sealer) = (settings, sealer) }

    public func key(for connection: Connection) -> String? {
        settings.data(forKey: connection.keyAccount).flatMap { sealer.open($0, for: connection.keyAccount) }.flatMap { String(data: $0, encoding: .utf8) }
    }

    public func brain(for connection: Connection) -> any Brain { connection.brain(key: key(for: connection)) }

    public func save(_ key: String, for connection: Connection) throws {
        settings.set(try sealer.seal(Data(key.utf8), for: connection.keyAccount), forKey: connection.keyAccount)
    }

    public func forget(_ connection: Connection) { settings.removeObject(forKey: connection.keyAccount) }
}
