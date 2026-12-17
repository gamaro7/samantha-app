import Foundation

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

/// Reading what an assistant answered, from the text of its window.
extension Assistant {
    private static let apps: Set<String> = [
        "claude", "chatgpt", "cursor", "codex", "grok", "grok build", "windsurf", "gemini", "perplexity", "deepseek", "copilot", "antigravity", "zed", "kimi",
        "lm studio", "ollama", "poe", "conductor",
    ]
    /// Whether an app is an AI one can write to.
    public static func isApp(_ name: String) -> Bool { apps.contains(name.lowercased()) }

    /// What the button reads while an answer is being written.
    public static let stopButtons: Set<String> = ["stop", "stop generating", "stop generation", "stop response", "stop streaming", "cancel generation", "cancel generating"]

    /// Programs in a terminal say how to stop them while they work, near the bottom.
    public static func isWorking(_ lines: [String]) -> Bool {
        lines.suffix(15).contains { $0.lowercased().contains(/(esc|escape|ctrl\+c|ctrl-c) to (interrupt|cancel|stop)/) }
    }

    /// The lines that weren't there before, without the message itself and the frames around the text.
    public static func answer(in lines: [String], since before: [String], to message: String) -> String {
        func bare(_ line: String) -> String { line.trimmingCharacters(in: frame) }
        var old = Dictionary(before.map { (bare($0), 1) }, uniquingKeysWith: +)
        var new: [String] = []
        for line in lines.map(bare) where !line.isEmpty {
            if let count = old[line], count > 0 { old[line] = count - 1 } else { new.append(line) }
        }
        // A terminal breaks the message into lines of its own.
        let said = Words.normalized(message).joined(separator: " ")
        let answer = new.drop { line in
            let words = Words.normalized(line).joined(separator: " ")
            return words.isEmpty || said.contains(words)
        }
        return answer.joined(separator: "\n")
    }

    private static let frame = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{2500}"..."\u{257F}"))
        .union(CharacterSet(charactersIn: ">❯›▌▐█⏺●•⎿✻✳✶✢✽·"))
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
