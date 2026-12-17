/// Things said to Samantha about herself. They work in every state and never reach an AI.
public enum SpokenControl: Equatable, Sendable {
    case stop
    /// Jump to her next sentence.
    case skip
    case sleep
    case carryOn
    /// The id of another profile.
    case switchTo(String)

    public static func parse(_ text: String, active: Profile, all: [Profile]) -> SpokenControl? {
        let wake = WakePhrase(active)
        let said = Words.normalized(wake.withoutName(text)).filter { $0 != "please" }
        let whole = Words.normalized(text).joined()
        if active.sleepPhrases.contains(where: { phrase in
            Words.normalized(phrase).joined() == whole || Words.normalized(wake.withoutName(phrase)) == said
        }) { return .sleep }

        let words = said.joined(separator: " ")
        if let control = fixed[words] { return control }
        for opening in switching where words.hasPrefix(opening + " ") {
            let name = words.dropFirst(opening.count + 1).split(separator: " ").map(String.init)
            if let profile = all.first(where: { WakePhrase($0).isName(name) }) { return .switchTo(profile.id) }
        }
        return nil
    }

    private static let fixed: [String: SpokenControl] = {
        let groups: [(SpokenControl, [String])] = [
            (.stop, ["stop", "stop it", "stop that", "stop talking", "stop stop", "be quiet", "quiet", "cancel", "cancel that",
                     "never mind", "nevermind", "enough", "that's enough"]),
            // The last four are what the transcriber makes of a short "skip".
            (.skip, ["skip", "skip that", "skip this", "skip it", "skip here", "skib", "skep", "scape"]),
            (.carryOn, ["continue", "carry on", "go on", "keep going"]),
        ]
        return Dictionary(uniqueKeysWithValues: groups.flatMap { control, phrases in phrases.map { ($0, control) } })
    }()

    private static let switching = [
        "switch to", "switch over to", "change to", "swap to", "let me talk to", "let me speak to", "i want to talk to",
        "i want to speak to", "can i talk to", "can i speak to",
    ]
}
