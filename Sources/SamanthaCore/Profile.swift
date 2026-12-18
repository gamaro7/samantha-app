import Foundation

public struct Profile: Codable, Equatable, Identifiable, Sendable {
    var schema: Int
    public var id: String
    public var name: String
    public var wakePhrase: String
    public var wakeVariants: [String]
    var sleepPhrases: [String]
    public var goodbye: String { "Goodbye \(name)" }
    public var pronouns: Pronouns { SpokenVoice[voice]?.isFemale == false ? .he : .she }
    public var voice: String
    public var callsYou: [String]
    public var personality: String
    public var speakingRules: String
    public var accentColor: String
}

public struct Pronouns: Equatable, Sendable {
    public let subject: String, object: String, possessive: String
    static let she = Pronouns(subject: "she", object: "her", possessive: "her")
    static let he = Pronouns(subject: "he", object: "him", possessive: "his")
}

public enum ProfileError: Error, Equatable {
    case fileTooLarge
    case unreadable
    case unsupportedSchema(Int)
    case invalid(field: String)
}

extension Profile {
    static let currentSchema = 1
    static let maxFileBytes = 64 * 1024
    public static let maxPersonalityCharacters = 2_000

    public static func load(from data: Data) throws -> Profile {
        guard data.count <= maxFileBytes else { throw ProfileError.fileTooLarge }
        guard var profile = try? JSONDecoder().decode(Profile.self, from: data) else {
            throw ProfileError.unreadable
        }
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
        try check("id", id.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,39}/) != nil)
        try check("name", Self.isLine(name, max: 40) && ProfileNames.isName(name))
        try check("wakePhrase", Self.isLine(wakePhrase, max: 60) && ProfileNames.isWakePhrase(wakePhrase))
        try check("wakeVariants", wakeVariants.count <= 40 && wakeVariants.allSatisfy {
            Self.isLine($0, max: 60) && ProfileNames.isVariant($0, of: wakePhrase)
        })
        try check("sleepPhrases", sleepPhrases.count <= 40 && sleepPhrases.allSatisfy { Self.isLine($0, max: 60) })
        try check("voice", SpokenVoice[voice] != nil)
        try check("callsYou", callsYou.count <= 10 && callsYou.allSatisfy { Self.isLine($0, max: 40) })
        try check("personality", personality.count + speakingRules.count <= Self.maxPersonalityCharacters)
        try check("accentColor", accentColor.wholeMatch(of: /#[0-9A-Fa-f]{6}/) != nil)
    }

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
