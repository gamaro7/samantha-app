public enum SpokenControl: Equatable, Sendable {
    case stop
    case skip
    case sleep
    case carryOn
    case switchTo(String)

    public static func parse(_ text: String, active: Profile, all: [Profile]) -> SpokenControl? {
        let wake = WakePhrase(active)
        let said = Words.normalized(wake.withoutName(text)).filter { $0 != "please" }
        let whole = Words.normalized(text).joined()
        if active.sleepPhrases.contains(where: { phrase in
            let bare = Words.normalized(wake.withoutName(phrase))
            return Words.normalized(phrase).joined() == whole || said.count >= bare.count && Array(said.suffix(bare.count)) == bare
                && said.dropLast(bare.count).allSatisfy { courtesies.contains($0) || wake.isName([$0]) }
        }) { return .sleep }

        let words = said.joined(separator: " ")
        if let control = fixed[words] { return control }
        for opening in switching where words.hasPrefix(opening + " ") {
            let name = words.dropFirst(opening.count + 1).split(separator: " ").map(String.init)
            if let profile = all.first(where: { WakePhrase($0).isName(name) }) { return .switchTo(profile.id) }
        }
        return nil
    }

    private static let courtesies: Set<String> = [
        "ok", "okay", "alright", "all", "right", "thanks", "thank", "you", "great", "cool", "perfect", "nice", "awesome", "yes", "yeah", "so", "well", "then",
    ]

    private static let fixed: [String: SpokenControl] = {
        let groups: [(SpokenControl, [String])] = [
            (.stop, ["stop", "stop it", "stop that", "stop talking", "stop stop", "be quiet", "quiet", "cancel", "cancel that",
                     "never mind", "nevermind", "enough", "that's enough"]),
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
