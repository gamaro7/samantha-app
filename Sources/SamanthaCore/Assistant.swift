/// The AI programs that run in a terminal, and what people call them.
public enum Assistant {
    /// The name of the program, and what to call it.
    static let programs: [(program: String, names: [String])] = [
        ("grok", ["grok build", "grok cli", "grok"]), ("claude", ["claude code", "claude cli", "claude"]), ("codex", ["codex", "codex cli"]),
        ("gemini", ["gemini cli", "gemini"]), ("opencode", ["open code", "opencode"]), ("aider", ["aider"]), ("cursor-agent", ["cursor agent", "cursor cli"]),
        ("copilot", ["copilot cli"]), ("amp", ["amp", "amp code"]),
    ]

    /// "Grok Build" is always the program. "Grok" alone is too, unless there is an app with that name.
    public static func program(named name: String, hasApp: Bool) -> String? {
        let name = Words.normalized(name).joined(separator: " ")
        guard let found = programs.first(where: { $0.names.contains(name) }) else { return nil }
        return hasApp && found.names.count > 1 && name == found.names.last ? nil : found.program
    }

    public static func name(of program: String) -> String {
        programs.first { $0.program == program }?.names[0].split(separator: " ").map { $0 == "cli" ? "CLI" : $0.capitalized }.joined(separator: " ") ?? program
    }
}

/// Two presses of Esc, close together.
public struct EscapeTwice: Sendable {
    static let apart = Duration.milliseconds(500)
    private var last: ContinuousClock.Instant?

    public init() {}

    /// True on the second one. Any other key in between starts over.
    public mutating func pressed(isEscape: Bool, at now: ContinuousClock.Instant = .now) -> Bool {
        guard isEscape else { last = nil; return false }
        defer { last = now }
        guard let last, now - last <= Self.apart else { return false }
        return true
    }
}
