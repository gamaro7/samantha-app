import Foundation

public struct WorkLimits: Sendable {
    public static let rounds = 25, time = Duration.seconds(5 * 60), sameFailure = 3, failuresBeforeSmart = 2

    public let allowedRounds: Int, allowedTime: Duration
    private var rounds = 0, failedRounds = 0, time = Duration.zero
    private var failures: [String: Int] = [:]

    public init(rounds: Int = Self.rounds, time: Duration = Self.time) { (allowedRounds, allowedTime) = (rounds, time) }

    public mutating func ended(_ failure: String?, took: Duration) {
        rounds += 1
        time += took
        if let failure {
            failedRounds += 1
            failures[failure, default: 0] += 1
        }
    }

    public var isReached: Bool { rounds >= allowedRounds || time >= allowedTime || failures.values.contains { $0 >= Self.sameFailure } }

    public var needsSmart: Bool { failedRounds >= Self.failuresBeforeSmart }
}

public enum RequestKind {
    private static let openings: Set<String> = [
        "please", "can", "could", "would", "will", "you", "now", "just", "okay", "ok", "and", "then", "also", "i", "want", "need", "to", "let's", "lets", "go", "ahead", "help", "me",
    ]
    private static let verbs: Set<String> = [
        "open", "click", "press", "type", "write", "scroll", "select", "choose", "pick", "send", "reply", "respond", "fill", "search", "find", "play", "pause", "close",
        "move", "drag", "copy", "paste", "save", "create", "make", "add", "delete", "remove", "rename", "export", "print", "set", "turn", "switch", "toggle", "change",
        "put", "show", "read", "summarize", "summarise", "draft", "book", "buy", "order", "check", "look", "run", "enter", "submit", "post", "download", "upload",
        "attach", "archive", "mark", "sort", "filter", "reload", "refresh", "maximize", "minimize", "arrange", "use", "log", "sign", "compose", "edit", "fix", "convert",
        "schedule", "start", "stop", "enable", "disable", "unsubscribe", "replace", "insert", "circle", "point", "highlight",
    ]
    private static let places: Set<String> = [
        "screen", "page", "window", "tab", "here", "button", "website", "site", "app", "document", "email", "mail", "message", "file", "folder", "article",
        "selected", "selection", "cursor", "spreadsheet", "conversation", "field", "menu", "this", "these", "safari", "chrome", "finder",
        "whatsapp", "imessage", "slack", "telegram", "discord", "gmail", "outlook", "inbox", "chat", "chats", "calendar", "reminders", "spotify",
        "firefox", "xcode", "facetime", "notification", "notifications",
    ]

    public static func needsScreen(_ request: String) -> Bool {
        let words = Words.normalized(request)
        if words.starts(with: ["tell", "me"]) || words.starts(with: ["what", "does"]) && !words.contains(where: places.contains) { return false }
        if ["tell", "ask", "message"].contains(words.first) { return true }
        if let first = words.first(where: { !openings.contains($0) }), verbs.contains(first) { return true }
        return words.contains(where: places.contains)
    }

    private static let promises: [[String]] = [
        ["i'll"], ["i", "will"], ["let", "me"], ["i'm", "going", "to"], ["on", "it"], ["right", "away"], ["coming", "right", "up"],
        ["one", "moment"], ["just", "a", "moment"], ["give", "me", "a"], ["opening"], ["checking"], ["looking"], ["sending"],
    ]

    public static func promises(_ spoken: String) -> Bool {
        let words = Words.normalized(spoken)
        return promises.contains { Words.appears($0, in: words) }
    }

    private static let small: Set<String> = [
        "the", "and", "but", "for", "from", "with", "that", "this", "these", "those", "there", "here", "what", "when", "where", "which", "who", "how",
        "you", "your", "yours", "i'm", "i'll", "i've", "i'd", "it's", "its", "his", "her", "him", "she", "they", "them", "our", "out", "into", "onto",
        "about", "some", "any", "all", "can", "could", "would", "will", "should", "please", "just", "now", "then", "also", "again", "too", "very",
        "say", "says", "saying", "said", "that's", "let's", "lets", "one", "get", "got", "are", "was", "were", "been", "have", "has", "had", "not",
        "don't", "okay", "hey", "thanks", "thank", "today", "tonight", "tomorrow", "yesterday", "something", "thing", "things",
    ]
    private static let asking: Set<String> = ["tell", "text", "message", "ask", "write"]

    public static func likeness(_ request: String, _ other: String) -> Int {
        func keywords(_ text: String) -> Set<String> { Set(Words.normalized(text).filter { $0.count >= 3 && !small.contains($0) }) }
        return keywords(request).intersection(keywords(other)).reduce(0) { $0 + (verbs.contains($1) || asking.contains($1) ? 1 : 2) }
    }

    public static func addition(_ request: String) -> String? {
        let words = Words.tokens(request)
        for opening in [["and", "also"], ["oh", "and"], ["and", "then"], ["after", "that"], ["also"], ["then"]]
        where words.count > opening.count && words.prefix(opening.count).map(\.word) == opening { return String(request[words[opening.count].range.lowerBound...]) }
        return nil
    }
}
