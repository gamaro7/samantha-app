public enum FaceWish: String, Sendable {
    case show = "yourself", hide = "their-screen", justHer, goAway, rest

    public static let forTheAI = [Self.show, .hide]

    private static let seeing = ["show", "open", "play", "watch", "let me see", "bring up", "pull up", "put on", "take me to", "go to"]

    public static func asksToSee(_ said: String) -> Bool {
        let words = " " + Words.normalized(said).joined(separator: " ") + " "
        return seeing.contains { words.contains(" \($0) ") }
    }
}

public enum SpokenControl: Equatable, Sendable {
    case stop
    case skip
    case sleep
    case carryOn
    case switchTo(String)
    case face(FaceWish)

    public static func parse(_ text: String, active: Profile, all: [Profile]) -> SpokenControl? {
        let wake = WakePhrase(active)
        if isGoodbye(text, wake, also: active.sleepPhrases) { return .sleep }
        let said = Words.normalized(wake.withoutName(text)).filter { $0 != "please" }
        let words = Words.withoutPoliteness(said[...]).joined(separator: " ")
        if let control = fixed[words] { return control }
        for opening in switching where words.hasPrefix(opening + " ") {
            let name = words.dropFirst(opening.count + 1).split(separator: " ").map(String.init)
            if let profile = all.first(where: { WakePhrase($0).isName(name) }) { return .switchTo(profile.id) }
        }
        return nil
    }

    private static func isGoodbye(_ text: String, _ wake: WakePhrase, also phrases: [String]) -> Bool {
        var words = Words.normalized(text).map { $0.replacing("'", with: "") }[...], isCalled = false
        func dropName(atEnd: Bool) -> Bool {
            for count in 1...3 where words.count >= count {
                let part = atEnd ? Array(words.suffix(count)) : Array(words.prefix(count))
                guard wake.isName(part) else { continue }
                if atEnd { words.removeLast(count) } else { words.removeFirst(count) }
                isCalled = true
                return true
            }
            return false
        }
        while let first = words.first, courtesies.contains(first) || dropName(atEnd: false) { if courtesies.contains(first) { words.removeFirst() } }
        let asked = Words.withoutPoliteOpening(words), isAsked = asked.count < words.count
        words = asked
        while !words.isEmpty {
            if dropName(atEnd: true) { continue }
            guard let ending = closings.first(where: { words.count > $0.count && Array(words.suffix($0.count)) == $0 }) else { break }
            words.removeLast(ending.count)
        }
        let core = words.joined()
        guard !core.isEmpty, !isAsked || words.count > 1 else { return false }
        if goodbyes.contains(core) || phrases.contains(where: { Words.normalized(wake.withoutName($0)).joined().replacing("'", with: "") == core }) { return true }
        if ["by", "night"].contains(core) { return isCalled }
        guard words.count >= 2, let last = words.last, last.count >= 3, firm.contains(words.dropLast().joined()) else { return false }
        return !courtesies.contains(last)
    }

    private static let goodbyes: Set<String> = [
        "bye", "byebye", "goodbye", "goodnight", "sleep", "gotosleep", "seeyou", "seeya", "seeyoulater", "seeyalater", "seeyousoon", "talktoyoulater",
        "talktoyousoon", "talklater", "catchyoulater", "thatsall", "thatisall", "thatllbeall", "thatwillbeall",
    ]
    private static let firm: Set<String> = ["bye", "byebye", "goodbye", "goodnight"]
    private static let closings: [[String]] = [["for", "now"], ["for", "today"], ["for", "tonight"], ["thank", "you"], ["thanks"], ["then"], ["again"]] + Words.politeEndings

    private static let courtesies: Set<String> = [
        "ok", "okay", "alright", "all", "right", "thanks", "thank", "you", "great", "cool", "perfect", "nice", "awesome", "yes", "yeah", "so", "well", "then",
        "hey", "oh", "and",
    ]

    static let stopping = [
        "stop", "stop it", "stop that", "stop talking", "stop stop", "stop scrolling", "stop the scrolling", "stop there", "stop right there", "stop here", "stop now", "be quiet", "quiet", "cancel", "cancel that",
        "never mind", "nevermind", "enough", "that's enough",
    ]
    static let goingOn = ["continue", "carry on", "go on", "keep going", "proceed"]

    private static let fixed: [String: SpokenControl] = {
        let groups: [(SpokenControl, [String])] = [
            (.stop, stopping),
            (.skip, ["skip", "skip that", "skip this", "skip it", "skip here", "skib", "skep", "scape"]),
            (.carryOn, goingOn),
            (.face(.show), [
                "show yourself", "show your self", "show me yourself", "show your face", "show me your face", "face to face", "go face to face", "start face to face", "show face to face",
                "let me see you",
            ]),
            (.face(.hide), ["show my screen", "show me my screen", "hide", "hide yourself"]),
            (.face(.justHer), ["stop showing it", "stop showing that", "stop showing this", "stop showing me that", "stop showing me this", "hide the window"]),
            (.face(.goAway), ["go away"]),
        ]
        return Dictionary(uniqueKeysWithValues: groups.flatMap { control, phrases in phrases.map { ($0, control) } })
    }()

    private static let switching = [
        "switch to", "switch over to", "change to", "swap to", "let me talk to", "let me speak to", "i want to talk to",
        "i want to speak to", "can i talk to", "can i speak to",
    ]
}
