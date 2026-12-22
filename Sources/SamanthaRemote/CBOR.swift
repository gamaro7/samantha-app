import Foundation

indirect enum CBOR: Hashable, Sendable {
    case unsigned(UInt64), negative(Int64), bytes(Data), text(String), array([CBOR]), map([CBOR: CBOR]), bool(Bool), null

    struct Broken: Error {}

    static func decode(_ data: Data) throws -> CBOR {
        var reader = Reader(bytes: [UInt8](data))
        let item = try reader.item(depth: 0)
        guard reader.at == reader.bytes.count else { throw Broken() }
        return item
    }

    static func decodeFirst(_ bytes: ArraySlice<UInt8>) throws -> (CBOR, length: Int) {
        var reader = Reader(bytes: Array(bytes))
        return (try reader.item(depth: 0), reader.at)
    }

    subscript(_ key: Int) -> CBOR? {
        guard case .map(let entries) = self else { return nil }
        return entries[key < 0 ? .negative(Int64(key)) : .unsigned(UInt64(key))]
    }

    subscript(_ key: String) -> CBOR? {
        guard case .map(let entries) = self else { return nil }
        return entries[.text(key)]
    }

    var data: Data? { if case .bytes(let data) = self { data } else { nil } }
    var string: String? { if case .text(let text) = self { text } else { nil } }
    var int: Int? {
        switch self {
        case .unsigned(let value) where value <= UInt64(Int.max): Int(value)
        case .negative(let value): Int(value)
        default: nil
        }
    }

    private struct Reader {
        let bytes: [UInt8]
        var at = 0

        mutating func item(depth: Int) throws -> CBOR {
            guard depth < 16, at < bytes.count else { throw Broken() }
            let first = bytes[at]
            at += 1
            let major = first >> 5, small = first & 0x1F
            if major == 7 {
                switch small {
                case 20: return .bool(false)
                case 21: return .bool(true)
                case 22: return .null
                default: throw Broken()
                }
            }
            let value = try argument(small)
            switch major {
            case 0: return .unsigned(value)
            case 1:
                guard value < UInt64(Int64.max) else { throw Broken() }
                return .negative(-1 - Int64(value))
            case 2: return .bytes(Data(try take(value)))
            case 3:
                guard let text = String(bytes: try take(value), encoding: .utf8) else { throw Broken() }
                return .text(text)
            case 4:
                guard value <= 1_000 else { throw Broken() }
                return .array(try (0..<value).map { _ in try item(depth: depth + 1) })
            case 5:
                guard value <= 1_000 else { throw Broken() }
                var entries: [CBOR: CBOR] = [:]
                for _ in 0..<value {
                    let key = try item(depth: depth + 1)
                    guard entries[key] == nil else { throw Broken() }
                    entries[key] = try item(depth: depth + 1)
                }
                return .map(entries)
            case 6: return try item(depth: depth + 1)
            default: throw Broken()
            }
        }

        private mutating func argument(_ small: UInt8) throws -> UInt64 {
            switch small {
            case 0..<24: return UInt64(small)
            case 24, 25, 26, 27:
                let count = 1 << Int(small - 24)
                return try take(UInt64(count)).reduce(0) { $0 << 8 | UInt64($1) }
            default: throw Broken()
            }
        }

        private mutating func take(_ count: UInt64) throws -> ArraySlice<UInt8> {
            guard count <= UInt64(bytes.count - at) else { throw Broken() }
            defer { at += Int(count) }
            return bytes[at..<at + Int(count)]
        }
    }
}
