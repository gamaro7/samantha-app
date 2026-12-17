import Foundation
import SamanthaBrain
import ServiceManagement

extension Date {
    /// Such as 2026-12-31, where the user is.
    var day: String { formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) }
}

/// What the app keeps on this Mac.
enum OwnData {
    static var folder: URL { URL.applicationSupportDirectory.appending(path: "Samantha", directoryHint: .isDirectory) }
    static var profiles: URL { folder.appending(path: "Profiles", directoryHint: .isDirectory) }
    static var transcripts: URL { folder.appending(path: "Transcripts", directoryHint: .isDirectory) }

    /// Adds one exchange to the file of today. Only called when the user switched this on.
    static func keep(asked: String, answered: String, by name: String, in folder: URL = transcripts, at now: Date = .now) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = folder.appending(path: "\(now.day).txt"), path = file.path(percentEncoded: false)
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        let time = now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        let asked = asked.isEmpty ? "" : "\(time) You: \(asked)\n"
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\(asked)\(time) \(name): \(answered)\n\n".utf8))
    }

    /// Models, profiles, transcripts, keys and settings. There is no way back.
    @MainActor
    static func deleteAll() async throws {
        _ = try? await ChatGPTAccount().signOut()
        try Keychain().deleteAll()
        if SMAppService.mainApp.status == .enabled { try? await SMAppService.mainApp.unregister() }
        if let domain = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: domain) }
        if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) { try FileManager.default.removeItem(at: folder) }
    }
}
