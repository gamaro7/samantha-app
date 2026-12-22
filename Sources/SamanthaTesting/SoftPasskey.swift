import CryptoKit
import Foundation
import SamanthaRemote

public struct SoftPasskey: Sendable {
    public let id = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
    public let site: String, origin: String
    public var count: UInt32 = 0
    public var hasFaceID = true
    private let key = P256.Signing.PrivateKey()

    public init(site: String, origin: String) { (self.site, self.origin) = (site, origin) }

    public func register(_ challenge: Data) -> (clientData: Data, attestation: Data) {
        let point = key.publicKey.x963Representation
        let cose = Data([0xA5, 0x01, 0x02, 0x03, 0x26, 0x20, 0x01, 0x21, 0x58, 0x20]) + point[1..<33] + Data([0x22, 0x58, 0x20]) + point[33..<65]
        let authData = header(flags: 0x41) + Data(count: 16) + Data([UInt8(id.count >> 8), UInt8(id.count & 0xFF)]) + id + cose
        let attestation = Data([0xA3]) + Self.text("fmt") + Self.text("none") + Self.text("attStmt") + Data([0xA0]) + Self.text("authData")
            + Data([0x59, UInt8(authData.count >> 8), UInt8(authData.count & 0xFF)]) + authData
        return (clientData("webauthn.create", challenge), attestation)
    }

    public mutating func sign(_ challenge: Data, origin: String? = nil) -> (clientData: Data, authenticatorData: Data, signature: Data) {
        if count > 0 { count += 1 }
        let authData = header(flags: 0x01), clientData = clientData("webauthn.get", challenge, origin: origin)
        let signature = try! key.signature(for: authData + Data(SHA256.hash(data: clientData))).derRepresentation
        return (clientData, authData, signature)
    }

    public static func opening(at time: Date = .now) -> Data {
        withUnsafeBytes(of: UInt64(time.timeIntervalSince1970 * 1_000).bigEndian) { Data($0) } + Data((0..<24).map { _ in UInt8.random(in: 0...255) })
    }

    public func clientData(_ kind: String, _ challenge: Data, origin: String? = nil) -> Data {
        let fields: [String: Any] = ["type": kind, "challenge": challenge.base64URL, "origin": origin ?? self.origin, "crossOrigin": false]
        return try! JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    }

    private func header(flags: UInt8) -> Data {
        Data(SHA256.hash(data: Data(site.utf8))) + Data([flags | (hasFaceID ? 0x04 : 0)]) + withUnsafeBytes(of: count.bigEndian) { Data($0) }
    }

    private static func text(_ text: String) -> Data { Data([0x60 | UInt8(text.utf8.count)]) + Data(text.utf8) }
}
