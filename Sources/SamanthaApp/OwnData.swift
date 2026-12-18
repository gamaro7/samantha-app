import Foundation
import SamanthaBrain
import ServiceManagement

extension Date {
    var day: String { formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) }
}

enum OwnData {
    static var folder: URL { URL.applicationSupportDirectory.appending(path: "Samantha", directoryHint: .isDirectory) }
    static var profiles: URL { folder.appending(path: "Profiles", directoryHint: .isDirectory) }
    static var history: URL { folder.appending(path: "History", directoryHint: .isDirectory) }
    static var memories: URL { folder.appending(path: "Memories.json") }
    static var lessons: URL { folder.appending(path: "Lessons.json") }

    @MainActor
    static func deleteAll() async throws {
        try Keychain().deleteAll()
        if SMAppService.mainApp.status == .enabled { try? await SMAppService.mainApp.unregister() }
        if let domain = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: domain) }
        if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) { try FileManager.default.removeItem(at: folder) }
    }
}
