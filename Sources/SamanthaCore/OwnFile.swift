import Foundation

package enum OwnFile {
    package static let encoder: JSONEncoder = { let coder = JSONEncoder(); coder.dateEncodingStrategy = .iso8601; return coder }()
    package static let decoder: JSONDecoder = { let coder = JSONDecoder(); coder.dateDecodingStrategy = .iso8601; return coder }()
    package static let fileMode = 0o600

    package static func makeFolder(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    package static func load<Value: Decodable>(_ type: Value.Type, from file: URL) throws -> Value { try decoder.decode(type, from: Data(contentsOf: file)) }

    package static func read<Value: Decodable>(_ type: Value.Type, from file: URL) -> Value? { try? load(type, from: file) }

    package static func write(_ value: some Encodable, to file: URL) {
        guard let data = try? encoder.encode(value) else { return }
        try? save(data, to: file)
    }

    package static func save(_ data: Data, to file: URL) throws {
        try makeFolder(file.deletingLastPathComponent())
        try data.write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: fileMode], ofItemAtPath: file.path(percentEncoded: false))
    }
}
