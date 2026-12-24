import CryptoKit
import Foundation

struct Stun: Equatable, Sendable {
    enum Kind: UInt16, Sendable {
        case allocate = 3, refresh = 4, send = 6, data = 7, permit = 8, bind = 9

        var request: UInt16 { rawValue }
        var note: UInt16 { rawValue | 0x0010 }
        var success: UInt16 { rawValue | 0x0100 }
        var failure: UInt16 { rawValue | 0x0110 }
    }

    struct Attribute: Equatable, Sendable {
        static let userType: UInt16 = 0x06, signature: UInt16 = 0x08, errorType: UInt16 = 0x09, channelType: UInt16 = 0x0C, lifeType: UInt16 = 0x0D
        static let peerType: UInt16 = 0x12, contentType: UInt16 = 0x13, realmType: UInt16 = 0x14, nonceType: UInt16 = 0x15, relayedType: UInt16 = 0x16, mappedType: UInt16 = 0x20

        let type: UInt16, value: Data

        static func user(_ name: String) -> Self { .init(type: userType, value: Data(name.utf8)) }
        static func realm(_ name: String) -> Self { .init(type: realmType, value: Data(name.utf8)) }
        static func nonce(_ text: String) -> Self { .init(type: nonceType, value: Data(text.utf8)) }
        static func content(_ data: Data) -> Self { .init(type: contentType, value: data) }
        static func error(_ code: Int) -> Self { .init(type: errorType, value: Data([0, 0, UInt8(code / 100), UInt8(code % 100)])) }
        static func life(_ seconds: UInt32) -> Self { .init(type: lifeType, value: seconds.bytes) }
        static func channel(_ number: UInt16) -> Self { .init(type: channelType, value: number.bytes + Data([0, 0])) }
        static func peer(_ host: String, _ port: UInt16) -> Self { address(peerType, host, port) }

        static func address(_ type: UInt16, _ host: String, _ port: UInt16) -> Self {
            let parts = host.split(separator: ".").compactMap { UInt8($0) }
            return .init(type: type, value: Data([0, 1]) + (port ^ UInt16(Stun.cookie >> 16)).bytes + Data(zip(parts, Stun.cookie.bytes).map { $0 ^ $1 }))
        }
    }

    static let cookie: UInt32 = 0x2112_A442, head = 20

    let kind: UInt16, id: Data, attributes: [Attribute]
    private var signedPart: Data?

    init(kind: UInt16, id: Data, attributes: [Attribute]) { (self.kind, self.id, self.attributes) = (kind, id, attributes) }

    init?(_ data: Data) {
        let bytes = Data(data)
        guard bytes.count >= Self.head, bytes[0] < 0x40, bytes.number(at: 2) == bytes.count - Self.head, bytes.count % 4 == 0, bytes[4..<8] == Self.cookie.bytes else { return nil }
        var found: [Attribute] = [], at = Self.head
        while at < bytes.count {
            let type = UInt16(bytes.number(at: at)), size = bytes.number(at: at + 2), end = at + 4 + size
            guard end <= bytes.count else { return nil }
            if type == Attribute.signature {
                signedPart = bytes[0..<2] + UInt16(at + 24 - Self.head).bytes + bytes[4..<at]
                found.append(.init(type: type, value: Data(bytes[(at + 4)..<end])))
                break
            }
            found.append(.init(type: type, value: Data(bytes[(at + 4)..<end])))
            at = end + Self.padding(size)
        }
        (kind, id, attributes) = (UInt16(bytes.number(at: 0)), Data(bytes[8..<Self.head]), found)
    }

    func data(key: Data?) -> Data {
        var body = Data()
        for each in attributes { body += each.type.bytes + UInt16(each.value.count).bytes + each.value + Data(count: Self.padding(each.value.count)) }
        let size = body.count + (key == nil ? 0 : 24), whole = kind.bytes + UInt16(size).bytes + Self.cookie.bytes + id + body
        guard let key else { return whole }
        return whole + Attribute.signature.bytes + UInt16(20).bytes + Data(HMAC<Insecure.SHA1>.authenticationCode(for: whole, using: SymmetricKey(data: key)))
    }

    func isSigned(with key: Data) -> Bool {
        guard let signedPart, let signature = self[Attribute.signature] else { return false }
        return HMAC<Insecure.SHA1>.isValidAuthenticationCode(signature, authenticating: signedPart, using: SymmetricKey(data: key))
    }

    subscript(_ type: UInt16) -> Data? { attributes.first { $0.type == type }?.value }

    var user: String? { self[Attribute.userType].map { String(decoding: $0, as: UTF8.self) } }
    var error: Int? { self[Attribute.errorType].flatMap { $0.count >= 4 ? Int($0[2]) * 100 + Int($0[3]) : nil } }
    var life: Int? { self[Attribute.lifeType].flatMap { $0.count == 4 ? $0.number(at: 0) << 16 | $0.number(at: 2) : nil } }
    var channel: UInt16? { self[Attribute.channelType].flatMap { $0.count == 4 ? UInt16($0.number(at: 0)) : nil } }

    var peer: (host: String, port: UInt16)? {
        guard let value = self[Attribute.peerType], value.count == 8, value[1] == 1 else { return nil }
        return (zip(value[4..<8], Self.cookie.bytes).map { String($0 ^ $1) }.joined(separator: "."), UInt16(value.number(at: 2)) ^ UInt16(Self.cookie >> 16))
    }

    static func padding(_ count: Int) -> Int { (4 - count % 4) % 4 }

    static func == (one: Stun, other: Stun) -> Bool { one.kind == other.kind && one.id == other.id && one.attributes == other.attributes }
}

extension FixedWidthInteger {
    var bytes: Data { withUnsafeBytes(of: bigEndian) { Data($0) } }
}

extension Data {
    func number(at offset: Int) -> Int { Int(self[startIndex + offset]) << 8 | Int(self[startIndex + offset + 1]) }
}
