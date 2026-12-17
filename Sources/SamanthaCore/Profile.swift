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
        guard var profile = try? JSONDecoder().decode(Profile.self, from: data) else {
            throw ProfileError.unreadable
        }
        // Left over from an earlier wake phrase, or a second one that nobody would see.
        let phrase = profile.wakePhrase
        profile.wakeVariants.removeAll { !ProfileNames.isVariant($0, of: phrase) }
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
        try check("name", Self.isLine(name, max: 40) && ProfileNames.isName(name))
        try check("wakePhrase", Self.isLine(wakePhrase, max: 60) && ProfileNames.isWakePhrase(wakePhrase))
        try check("wakeVariants", wakeVariants.count <= 40 && wakeVariants.allSatisfy {
            Self.isLine($0, max: 60) && ProfileNames.isVariant($0, of: wakePhrase)
        })
        try check("sleepPhrases", (1...40).contains(sleepPhrases.count) && sleepPhrases.allSatisfy { Self.isLine($0, max: 60) })
        try check("voice", SpokenVoice[voice] != nil)
        try check("callsYou", callsYou.count <= 10 && callsYou.allSatisfy { Self.isLine($0, max: 40) })
        try check("personality", personality.count + speakingRules.count <= Self.maxPersonalityCharacters)
        try check("accentColor", accentColor.wholeMatch(of: /#[0-9A-Fa-f]{6}/) != nil)
    }

    /// Gives it another name, also where its sleep phrases say the old one.
    public mutating func rename(to new: String) {
        let old = "\\b\(NSRegularExpression.escapedPattern(for: name))\\b", template = NSRegularExpression.escapedTemplate(for: new)
        let phrases = sleepPhrases.map { $0.replacingOccurrences(of: old, with: template, options: [.regularExpression, .caseInsensitive]) }
            .filter { Self.isLine($0, max: 60) }
        if !phrases.isEmpty { sleepPhrases = phrases }
        name = new
    }

    private static func isLine(_ text: String, max: Int) -> Bool {
        text.count <= max
            && !text.trimmingCharacters(in: .whitespaces).isEmpty
            && text.rangeOfCharacter(from: .newlines.union(.controlCharacters)) == nil
    }
}
