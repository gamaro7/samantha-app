import Foundation

/// The profiles that come with the app, and the user's own. Each of the user's is a file of its own, so changing one
/// can't touch another.
public struct ProfileStore: Sendable {
    public private(set) var profiles: [Profile] = []
    public static let standard = "samantha"
    private static let order = [standard, "jarvis", "alfred"]

    private let original: [Profile]
    private var mine: [Profile]
    private let own: URL?

    /// A file in `own` with the id of a built-in profile is the user's edited version of it. Files that can't be
    /// read are left out, so one bad file never stops the app.
    public init(builtIn: URL, own: URL? = nil) throws {
        original = Self.read(builtIn).sorted { (Self.order.firstIndex(of: $0.id) ?? .max, $0.name) < (Self.order.firstIndex(of: $1.id) ?? .max, $1.name) }
        guard original.contains(where: { $0.id == Self.standard }) else { throw ProfileError.unreadable }
        self.own = own
        mine = own.map(Self.read) ?? []
        sort()
    }

    public subscript(id: String) -> Profile? { profiles.first { $0.id == id } }

    public func isBuiltIn(_ id: String) -> Bool { original.contains { $0.id == id } }
    /// A built-in profile the user has changed.
    public func isEdited(_ id: String) -> Bool { isBuiltIn(id) && mine.contains { $0.id == id } }

    // MARK: - Changing

    /// Saves a changed or a new profile.
    public mutating func save(_ profile: Profile) throws {
        try profile.validate()
        guard let own else { throw CocoaError(.fileNoSuchFile) }
        if original.contains(profile) {
            try remove(profile.id)
        } else {
            try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
            try Self.data(profile).write(to: Self.file(profile.id, in: own), options: .atomic)
            mine.removeAll { $0.id == profile.id }
            mine.append(profile)
        }
        sort()
    }

    /// Deletes one of the user's own. A built-in profile goes back to how it came.
    public mutating func delete(_ id: String) throws {
        try remove(id)
        sort()
    }

    /// The same under another name, ready to be changed. Not saved yet.
    public func copy(of profile: Profile) -> Profile {
        var new = profile
        let name = String(profile.name.prefix(34))
        new.name = (0...).lazy.map { $0 == 0 ? "\(name) copy" : "\(name) copy \($0 + 1)" }.first { name in !profiles.contains { $0.name == name } }!
        new.id = freeID(for: new.name)
        return new
    }

    /// Adds a file from somewhere else. It never replaces a profile that is here already.
    public mutating func add(_ data: Data) throws -> Profile {
        var new = try Profile.load(from: data)
        if let same = profiles.first(where: { $0 == new }) { return same }
        if self[new.id] != nil { new.id = freeID(for: new.name) }
        try save(new)
        return new
    }

    /// A file to share.
    public static func data(_ profile: Profile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(profile)
    }

    // MARK: -

    private mutating func sort() {
        let changed = mine
        profiles = original.map { profile in changed.first { $0.id == profile.id } ?? profile }
            + changed.filter { !isBuiltIn($0.id) }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    private mutating func remove(_ id: String) throws {
        guard let own, mine.contains(where: { $0.id == id }) else { return }
        do { try FileManager.default.removeItem(at: Self.file(id, in: own)) } catch CocoaError.fileNoSuchFile {}
        mine.removeAll { $0.id == id }
    }

    private func freeID(for name: String) -> String {
        let plain = name.lowercased().folding(options: .diacriticInsensitive, locale: nil).split { !$0.isASCII || !$0.isLetter && !$0.isNumber }.joined(separator: "-")
        let start = plain.isEmpty ? "profile" : String(plain.prefix(30))
        return (1...).lazy.map { $0 == 1 ? start : "\(start)-\($0)" }.first { self[$0] == nil }!
    }

    /// Ids are checked, so this can't lead out of the folder.
    private static func file(_ id: String, in folder: URL) -> URL { folder.appending(path: "\(id).json") }

    private static func read(_ folder: URL) -> [Profile] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= Profile.maxFileBytes,
                let data = try? Data(contentsOf: file), let profile = try? Profile.load(from: data)
            else { return nil }
            // The name of the file is the id. Otherwise two files could claim the same one.
            return profile.id == file.deletingPathExtension().lastPathComponent ? profile : nil
        }
    }
}
