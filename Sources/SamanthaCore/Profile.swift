import Foundation

/// Who you are talking to. A profile changes style only: it has no field for safety, permissions,
/// the AI connection or shortcuts, and unknown fields in a file are ignored.
public struct Profile: Codable, Equatable, Identifiable, Sendable {
    public var schema: Int
    public var id: String
    public var name: String
    public var wakePhrase: String
    /// Other spellings the transcriber is known to produce for the wake phrase.
    public var wakeVariants: [String]
    public var sleepPhrases: [String]
    /// Kokoro voice name, such as `af_aoede`.
    public var voice: String
    /// What the profile calls the user.
    public var callsYou: [String]
    public var personality: String
    public var speakingRules: String
    /// `#RRGGBB`
    public var accentColor: String
}

public enum ProfileError: Error, Equatable {
    case fileTooLarge
    case unreadable
    case unsupportedSchema(Int)
    case invalid(field: String)
}

extension Profile {
    public static let currentSchema = 1
    public static let maxFileBytes = 64 * 1024
    /// Cap on personality and speaking rules together.
    public static let maxPersonalityCharacters = 2_000

    /// Reads a profile file. Files may come from other people, so every field is checked.
    public static func load(from data: Data) throws -> Profile {
        guard data.count <= maxFileBytes else { throw ProfileError.fileTooLarge }
        guard let profile = try? JSONDecoder().decode(Profile.self, from: data) else {
            throw ProfileError.unreadable
        }
        try profile.validate()
        return profile
    }

    public func validate() throws {
        guard schema == Self.currentSchema else { throw ProfileError.unsupportedSchema(schema) }

        func check(_ field: String, _ ok: Bool) throws {
            if !ok { throw ProfileError.invalid(field: field) }
        }
        // The id becomes a file name, so it can't hold separators or dots.
        try check("id", id.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,39}/) != nil)
        try check("name", Self.isLine(name, max: 40))
        try check("wakePhrase", Self.isLine(wakePhrase, max: 60))
        try check("wakeVariants", wakeVariants.count <= 40 && wakeVariants.allSatisfy { Self.isLine($0, max: 60) })
        try check("sleepPhrases", (1...40).contains(sleepPhrases.count) && sleepPhrases.allSatisfy { Self.isLine($0, max: 60) })
        try check("voice", voice.wholeMatch(of: /[a-z]{2}_[a-z0-9]{1,30}/) != nil)
        try check("callsYou", callsYou.count <= 10 && callsYou.allSatisfy { Self.isLine($0, max: 40) })
        try check("personality", personality.count + speakingRules.count <= Self.maxPersonalityCharacters)
        try check("accentColor", accentColor.wholeMatch(of: /#[0-9A-Fa-f]{6}/) != nil)
    }

    private static func isLine(_ text: String, max: Int) -> Bool {
        text.count <= max
            && !text.trimmingCharacters(in: .whitespaces).isEmpty
            && text.rangeOfCharacter(from: .newlines.union(.controlCharacters)) == nil
    }
}
