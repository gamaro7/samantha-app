import Foundation

public struct WorkLimits: Sendable {
    public static let rounds = 25, time = Duration.seconds(5 * 60), sameFailure = 3, failuresBeforeSmart = 2

    private var rounds = 0, failedRounds = 0, time = Duration.zero
    private var failures: [String: Int] = [:]

    public init() {}

    public mutating func ended(_ failure: String?, took: Duration) {
        rounds += 1
        time += took
        if let failure {
            failedRounds += 1
            failures[failure, default: 0] += 1
        }
    }

    public var isReached: Bool { rounds >= Self.rounds || time >= Self.time || failures.values.contains { $0 >= Self.sameFailure } }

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
    ]

    public static func needsScreen(_ request: String) -> Bool {
        let words = Words.normalized(request)
        if words.starts(with: ["tell", "me"]) || words.starts(with: ["what", "does"]) && !words.contains(where: places.contains) { return false }
        if ["tell", "ask", "message"].contains(words.first) { return true }
        if let first = words.first(where: { !openings.contains($0) }), verbs.contains(first) { return true }
        return words.contains(where: places.contains)
    }

    public static func addition(_ request: String) -> String? {
        let words = Words.tokens(request)
        for opening in [["and", "also"], ["oh", "and"], ["and", "then"], ["after", "that"], ["also"], ["then"]]
        where words.count > opening.count && words.prefix(opening.count).map(\.word) == opening { return String(request[words[opening.count].range.lowerBound...]) }
        return nil
    }
}
