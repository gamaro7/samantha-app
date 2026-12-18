import Foundation

enum OwnFile {
    static let encoder: JSONEncoder = { let coder = JSONEncoder(); coder.dateEncodingStrategy = .iso8601; return coder }()
    static let decoder: JSONDecoder = { let coder = JSONDecoder(); coder.dateDecodingStrategy = .iso8601; return coder }()
    static let fileMode = 0o600

    static func makeFolder(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    static func read<Value: Decodable>(_ type: Value.Type, from file: URL) -> Value? {
        try? decoder.decode(type, from: Data(contentsOf: file))
    }

    static func write(_ value: some Encodable, to file: URL) {
        try? makeFolder(file.deletingLastPathComponent())
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: fileMode], ofItemAtPath: file.path(percentEncoded: false))
    }
}
