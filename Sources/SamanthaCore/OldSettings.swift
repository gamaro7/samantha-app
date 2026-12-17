import Foundation

/// The settings file of the earlier Python version. It is read once, so nobody has to start over, and never changed.
public struct OldSettings: Equatable, Sendable {
    /// The profile that was in use, with the user's own voice, names and phrases.
    public private(set) var profile: Profile
    /// The app that messages went to.
    public private(set) var writesIn: String?
    public private(set) var goesBack: Bool?
    /// What was set there and has no meaning here.
    public private(set) var notNeeded: [String]

    public static var file: URL { URL.homeDirectory.appending(path: ".samantha/config.json") }

    /// Nil when there is nothing to bring over.
    public init?(_ data: Data, profiles: [Profile]) {
        guard data.count <= Profile.maxFileBytes, let old = try? JSONSerialization.jsonObject(with: data) as? [String: Any], !old.isEmpty else { return nil }
        let id = (old["profile"] as? String)?.trimmingCharacters(in: .whitespaces).lowercased() ?? ProfileStore.standard
        guard let found = profiles.first(where: { $0.id == id }) ?? profiles.first(where: { $0.id == ProfileStore.standard }) else { return nil }
        profile = found

        let isSetByUser: (String) -> Bool = { old[$0].map { !($0 is NSNull) } ?? false }
        notNeeded = ["injection_mode", "min_audio_energy", "ai_process_pattern", "ai_window_titles", "ide_focus_commands", "input_device", "output_device"]
            .filter(isSetByUser)
        writesIn = Self.lines(old["target_app"]).first.map { String($0.prefix(60)) }
        goesBack = Self.flag(old["restore_focus"])

        // Each is tried alone, so one that can't be used here doesn't cost the others.
        if let voice = old["voice"] as? String { keep { $0.voice = voice } }
        if let names = Self.names(old, for: found) { keep { $0.callsYou = names } }
        let wake = Self.lines(old["wake_words"]).map(\.capitalized)
        let phrases = wake.filter { $0.hasPrefix("Hey ") } + wake
        if let phrase = phrases.first(where: ProfileNames.isWakePhrase), Words.normalized(phrase) != Words.normalized(found.wakePhrase) {
            keep {
                $0.wakePhrase = phrase
                $0.wakeVariants = wake.filter { $0 != phrase && ProfileNames.isVariant($0, of: phrase) }
            }
        }
        for phrase in Self.lines(old["deactivation_words"]) where !profile.sleepPhrases.contains(where: { Words.normalized($0) == Words.normalized(phrase) }) {
            keep { $0.sleepPhrases.append(phrase) }
        }
    }

    private mutating func keep(_ change: (inout Profile) -> Void) {
        var new = profile
        change(&new)
        if (try? new.validate()) != nil { profile = new }
    }

    /// What she called the user. "You" was in the old lists, and is no name.
    private static func names(_ old: [String: Any], for profile: Profile) -> [String]? {
        if let names = old["user_names"] as? [Any] { return Array(lines(names).filter { $0.lowercased() != "you" }.prefix(10)) }
        if let name = old["user_name"] as? String { return lines(name) }
        return flag(old["theodore"]) == false && profile.id == ProfileStore.standard ? [] : nil
    }

    private static func flag(_ value: Any?) -> Bool? { value as? Bool ?? (value as? String).map { $0.lowercased() == "true" } }

    /// A list, or words with commas between them.
    private static func lines(_ value: Any?) -> [String] {
        let all = (value as? [Any])?.compactMap { $0 as? String } ?? (value as? String)?.components(separatedBy: ",") ?? []
        return all.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
