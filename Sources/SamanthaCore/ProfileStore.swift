import Foundation

/// The profiles that come with the app, and the user's own.
public struct ProfileStore: Sendable {
    public private(set) var profiles: [Profile]
    public static let standard = "samantha"

    /// A file in `own` with the id of a built-in profile is the user's edited version of it. Files that can't be
    /// read are left out, so one bad file never stops the app.
    public init(builtIn: URL, own: URL? = nil) throws {
        let edited = own.map(Self.read) ?? []
        let original = Self.read(builtIn)
        guard original.contains(where: { $0.id == Self.standard }) else { throw ProfileError.unreadable }
        let order = [Self.standard, "jarvis", "alfred"]
        profiles = original.map { profile in edited.first { $0.id == profile.id } ?? profile }
            .sorted { (order.firstIndex(of: $0.id) ?? .max, $0.name) < (order.firstIndex(of: $1.id) ?? .max, $1.name) }
        profiles += edited.filter { mine in !original.contains { $0.id == mine.id } }.sorted { $0.name < $1.name }
    }

    public subscript(id: String) -> Profile? { profiles.first { $0.id == id } }

    private static func read(_ folder: URL) -> [Profile] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            guard let data = try? Data(contentsOf: file) else { return nil }
            return try? Profile.load(from: data)
        }
    }
}
