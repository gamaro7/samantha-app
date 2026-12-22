import CryptoKit
import Foundation

public struct Passkey: Codable, Equatable, Sendable {
    public let id: Data
    public let publicKey: Data
    public internal(set) var signCount: UInt32

    public enum Problem: Error, Equatable {
        case broken, wrongKind, wrongChallenge, wrongOrigin, wrongSite, noFaceID, notES256, wrongKey, badSignature, replayed
    }

    public struct Expected: Sendable {
        public let challenge: Data, origin: String, site: String
        public init(challenge: Data, origin: String, site: String) { (self.challenge, self.origin, self.site) = (challenge, origin, site) }
    }

    public static func registered(clientData: Data, attestation: Data, expecting expected: Expected) throws(Problem) -> Passkey {
        try check(clientData, kind: "webauthn.create", expected)
        guard let object = try? CBOR.decode(attestation), let data = object["authData"]?.data else { throw .broken }
        let auth = try Authenticator(data, site: expected.site)
        guard let attested = auth.attested else { throw .broken }
        return attested
    }

    public mutating func signedIn(clientData: Data, authenticatorData: Data, signature: Data, expecting expected: Expected) throws(Problem) {
        try Self.check(clientData, kind: "webauthn.get", expected)
        let auth = try Authenticator(authenticatorData, site: expected.site)
        guard let key = try? P256.Signing.PublicKey(x963Representation: publicKey) else { throw .wrongKey }
        guard let signed = try? P256.Signing.ECDSASignature(derRepresentation: signature) else { throw .badSignature }
        guard key.isValidSignature(signed, for: authenticatorData + Data(SHA256.hash(data: clientData))) else { throw .badSignature }
        guard auth.signCount == 0 && signCount == 0 || auth.signCount > signCount else { throw .replayed }
        signCount = auth.signCount
    }

    private static func check(_ clientData: Data, kind: String, _ expected: Expected) throws(Problem) {
        guard let fields = (try? JSONSerialization.jsonObject(with: clientData)) as? [String: Any] else { throw .broken }
        guard fields["type"] as? String == kind else { throw .wrongKind }
        guard let challenge = (fields["challenge"] as? String).flatMap(Data.init(base64URL:)), challenge == expected.challenge else { throw .wrongChallenge }
        guard fields["origin"] as? String == expected.origin, fields["crossOrigin"] as? Bool != true, fields["topOrigin"] == nil else { throw .wrongOrigin }
    }

    private struct Authenticator {
        let signCount: UInt32
        var attested: Passkey?

        init(_ data: Data, site: String) throws(Problem) {
            let bytes = [UInt8](data)
            guard bytes.count >= 37 else { throw .broken }
            guard Data(bytes[0..<32]) == Data(SHA256.hash(data: Data(site.utf8))) else { throw .wrongSite }
            let flags = bytes[32]
            guard flags & 0x01 != 0, flags & 0x04 != 0 else { throw .noFaceID }
            signCount = bytes[33..<37].reduce(0) { $0 << 8 | UInt32($1) }
            guard flags & 0x40 != 0 else { return }
            guard bytes.count >= 55 else { throw .broken }
            let idLength = Int(bytes[53]) << 8 | Int(bytes[54])
            guard idLength > 0, idLength <= 1_023, bytes.count > 55 + idLength else { throw .broken }
            let id = Data(bytes[55..<55 + idLength])
            guard let (key, _) = try? CBOR.decodeFirst(bytes[(55 + idLength)...]) else { throw .broken }
            guard key[1]?.int == 2, key[3]?.int == -7, key[-1]?.int == 1, let x = key[-2]?.data, let y = key[-3]?.data, x.count == 32, y.count == 32 else { throw .notES256 }
            let point = Data([4]) + x + y
            guard (try? P256.Signing.PublicKey(x963Representation: point)) != nil else { throw .wrongKey }
            attested = Passkey(id: id, publicKey: point, signCount: signCount)
        }
    }
}

extension Data {
    public init?(base64URL text: String) {
        var plain = text.replacing("-", with: "+").replacing("_", with: "/")
        plain += String(repeating: "=", count: (4 - plain.count % 4) % 4)
        self.init(base64Encoded: plain)
    }

    public var base64URL: String { base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "") }
}
