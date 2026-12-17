import CryptoKit
import Foundation
import Security

extension Data {
    var base64URL: String {
        base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
    }

    init?(base64URL text: some StringProtocol) {
        var text = String(text).replacing("-", with: "+").replacing("_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        self.init(base64Encoded: text)
    }

    static func random(_ count: Int) -> Data {
        Data(SymmetricKey(size: .init(bitCount: count * 8)).withUnsafeBytes(Array.init))
    }
}

/// Checks who signed in: the signature, then the issuer, audience, expiry and nonce.
struct IDToken: Equatable, Sendable {
    struct Invalid: Error, Equatable { let reason: String }

    let subject: String
    let email: String?

    static func verify(
        _ token: String, keys: Data, issuer: String, audience: String, nonce: String, now: Date = .now
    ) throws -> IDToken {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, let header = object(parts[0]), let claims = object(parts[1]),
            let signature = Data(base64URL: parts[2])
        else { throw Invalid(reason: "format") }
        guard header["alg"] as? String == "RS256", let id = header["kid"] as? String else {
            throw Invalid(reason: "algorithm")
        }
        guard let key = publicKey(id, in: keys) else { throw Invalid(reason: "unknown key") }
        guard SecKeyVerifySignature(
            key, .rsaSignatureMessagePKCS1v15SHA256, Data("\(parts[0]).\(parts[1])".utf8) as CFData,
            signature as CFData, nil)
        else { throw Invalid(reason: "signature") }

        guard claims["iss"] as? String == issuer else { throw Invalid(reason: "issuer") }
        let audiences = claims["aud"] as? [String] ?? (claims["aud"] as? String).map { [$0] } ?? []
        guard audiences.contains(audience) else { throw Invalid(reason: "audience") }
        guard let expiry = claims["exp"] as? Double, expiry > now.timeIntervalSince1970 else {
            throw Invalid(reason: "expired")
        }
        guard claims["nonce"] as? String == nonce else { throw Invalid(reason: "nonce") }
        guard let subject = claims["sub"] as? String, !subject.isEmpty else { throw Invalid(reason: "subject") }
        return IDToken(subject: subject, email: claims["email"] as? String)
    }

    private static func object(_ part: Substring) -> [String: Any]? {
        Data(base64URL: part).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    private static func publicKey(_ id: String, in keys: Data) -> SecKey? {
        guard let set = try? JSONSerialization.jsonObject(with: keys) as? [String: Any],
            let key = (set["keys"] as? [[String: Any]])?.first(where: { $0["kid"] as? String == id }),
            key["kty"] as? String == "RSA",
            let modulus = (key["n"] as? String).flatMap({ Data(base64URL: $0) }),
            let exponent = (key["e"] as? String).flatMap({ Data(base64URL: $0) })
        else { return nil }
        let der = derSequence([derInteger(modulus), derInteger(exponent)])
        let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic]
        return SecKeyCreateWithData(der as CFData, attributes as CFDictionary, nil)
    }

    private static func derInteger(_ value: Data) -> Data {
        var bytes = Data(value.drop { $0 == 0 })
        if bytes.first.map({ $0 >= 0x80 }) ?? true { bytes.insert(0, at: bytes.startIndex) }
        return Data([0x02]) + derLength(bytes.count) + bytes
    }

    private static func derSequence(_ items: [Data]) -> Data {
        let body = items.reduce(Data(), +)
        return Data([0x30]) + derLength(body.count) + body
    }

    private static func derLength(_ count: Int) -> Data {
        guard count >= 0x80 else { return Data([UInt8(count)]) }
        var bytes = withUnsafeBytes(of: count.bigEndian) { Data($0.drop { $0 == 0 }) }
        bytes.insert(0x80 | UInt8(bytes.count), at: bytes.startIndex)
        return bytes
    }
}
