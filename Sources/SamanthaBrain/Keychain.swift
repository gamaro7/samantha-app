import Foundation
import Security

/// Keys and tokens. They live only here: never in settings, logs or files.
public struct Keychain: Sendable {
    public static let service = "app.samantha.mac"

    public struct Failure: Error, Equatable { public let status: OSStatus }

    private let service: String
    public init(service: String = Keychain.service) { self.service = service }

    private func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    public func read(_ account: String) throws -> Data? {
        var query = query(account)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Failure(status: status) }
        return result as? Data
    }

    /// A saved API key.
    public func key(_ account: String) throws -> String? { try read(account).flatMap { String(data: $0, encoding: .utf8) } }

    public func save(_ data: Data, _ account: String) throws {
        var status = SecItemUpdate(query(account) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query(account)
            item[kSecValueData] = data
            item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    public func delete(_ account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
    }

    /// Everything she ever saved here.
    public func deleteAll() throws {
        let all: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
        var status = errSecSuccess
        // Each call may remove only one.
        while status == errSecSuccess { status = SecItemDelete(all as CFDictionary) }
        guard status == errSecItemNotFound else { throw Failure(status: status) }
    }
}
