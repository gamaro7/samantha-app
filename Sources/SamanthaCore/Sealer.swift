import CryptoKit
import Foundation
import Security

package protocol AgreementKey {
    var publicKey: P256.KeyAgreement.PublicKey { get }
    func sharedSecretFromKeyAgreement(with publicKeyShare: P256.KeyAgreement.PublicKey) throws -> SharedSecret
}

extension SecureEnclave.P256.KeyAgreement.PrivateKey: AgreementKey {}
extension P256.KeyAgreement.PrivateKey: AgreementKey {}

package struct Chip: Sendable {
    let make: @Sendable () throws -> (any AgreementKey, Data)
    let restore: @Sendable (Data) throws -> any AgreementKey

    package init(make: @escaping @Sendable () throws -> (any AgreementKey, Data), restore: @escaping @Sendable (Data) throws -> any AgreementKey) {
        (self.make, self.restore) = (make, restore)
    }

    static let secureEnclave = Chip(make: {
        guard SecureEnclave.isAvailable, let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, nil) else {
            throw Sealer.Problem.noChip
        }
        let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
        return (key, key.dataRepresentation)
    }, restore: { try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: $0) })
}

package struct Sealer: Sendable {
    package enum Problem: LocalizedError, Equatable {
        case noChip
        package var errorDescription: String? { "This Mac has no security chip." }
    }

    private let file: URL, chip: Chip

    package init(folder: URL = Samantha.folder) { self.init(file: folder.appending(path: "Seal"), chip: .secureEnclave) }
    package init(file: URL, chip: Chip) { (self.file, self.chip) = (file, chip) }

    private static let shareLength = 65

    package func seal(_ secret: Data, for label: String) throws -> Data {
        let key = try existing() ?? made(), once = P256.KeyAgreement.PrivateKey()
        let shared = try once.sharedSecretFromKeyAgreement(with: key.publicKey)
        let box = try AES.GCM.seal(secret, using: Self.derived(shared, once.publicKey, key.publicKey), authenticating: Data(label.utf8))
        return once.publicKey.x963Representation + box.combined!
    }

    package func open(_ sealed: Data, for label: String) -> Data? {
        guard sealed.count > Self.shareLength, let key = existing(), let share = try? P256.KeyAgreement.PublicKey(x963Representation: sealed.prefix(Self.shareLength)),
            let shared = try? key.sharedSecretFromKeyAgreement(with: share), let box = try? AES.GCM.SealedBox(combined: sealed.dropFirst(Self.shareLength))
        else { return nil }
        return try? AES.GCM.open(box, using: Self.derived(shared, share, key.publicKey), authenticating: Data(label.utf8))
    }

    private static func derived(_ shared: SharedSecret, _ share: P256.KeyAgreement.PublicKey, _ own: P256.KeyAgreement.PublicKey) -> SymmetricKey {
        shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: share.x963Representation + own.x963Representation, outputByteCount: 32)
    }

    private func existing() -> (any AgreementKey)? { (try? Data(contentsOf: file)).flatMap { try? chip.restore($0) } }

    private func made() throws -> any AgreementKey {
        let (key, kept) = try chip.make()
        try OwnFile.save(kept, to: file)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var marked = file
        do { try marked.setResourceValues(values) } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
        return key
    }
}
