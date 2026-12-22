import CryptoKit
import SamanthaCore

extension Chip {
    package static let software = Chip(make: { let key = P256.KeyAgreement.PrivateKey(); return (key, key.rawRepresentation) }, restore: { try P256.KeyAgreement.PrivateKey(rawRepresentation: $0) })
    package static let missing = Chip(make: { throw Sealer.Problem.noChip }, restore: { _ in throw Sealer.Problem.noChip })
}
