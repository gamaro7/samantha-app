import Foundation

public enum Assistant {
    static let programs: [(program: String, names: [String])] = [
        ("grok", ["grok build", "grok cli", "grok"]), ("claude", ["claude code", "claude cli", "claude"]), ("codex", ["codex", "codex cli"]),
        ("gemini", ["gemini cli", "gemini"]), ("opencode", ["open code", "opencode"]), ("aider", ["aider"]), ("cursor-agent", ["cursor agent", "cursor cli"]),
        ("copilot", ["copilot cli"]), ("amp", ["amp", "amp code"]),
    ]

    public static func program(named name: String, hasApp: Bool) -> String? {
        let name = Words.normalized(name).joined(separator: " ")
        guard let found = programs.first(where: { $0.names.contains(name) }) else { return nil }
        return hasApp && found.names.count > 1 && name == found.names.last ? nil : found.program
    }

    public static func name(of program: String) -> String {
        programs.first { $0.program == program }?.names[0].split(separator: " ").map { $0 == "cli" ? "CLI" : $0.capitalized }.joined(separator: " ") ?? program
    }
}

extension Assistant {
    private static let apps: Set<String> = [
        "claude", "chatgpt", "cursor", "codex", "grok", "grok build", "windsurf", "gemini", "perplexity", "deepseek", "copilot", "antigravity", "zed", "kimi",
        "lm studio", "ollama", "poe", "conductor",
    ]
    public static func isApp(_ name: String) -> Bool { apps.contains(name.lowercased()) }

    public static let stopButtons: Set<String> = ["stop", "stop generating", "stop generation", "stop response", "stop streaming", "cancel generation", "cancel generating"]

    private nonisolated(unsafe) static let interrupting = /(esc|escape|ctrl\+c|ctrl-c) to (interrupt|cancel|stop)/

    public static func isWorking(_ lines: [String]) -> Bool {
        lines.suffix(15).contains { $0.lowercased().contains(interrupting) }
    }

    public static func answer(in lines: [String], since before: [String], to message: String) -> String {
        func bare(_ line: String) -> String { line.trimmingCharacters(in: frame) }
        var old = Dictionary(before.map { (bare($0), 1) }, uniquingKeysWith: +)
        var new: [String] = []
        for line in lines.map(bare) where !line.isEmpty {
            if let count = old[line], count > 0 { old[line] = count - 1 } else { new.append(line) }
        }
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

public struct EscapeTwice: Sendable {
    static let apart = Duration.milliseconds(500)
    private var last: ContinuousClock.Instant?

    public init() {}

    public mutating func pressed(isEscape: Bool, at now: ContinuousClock.Instant = .now) -> Bool {
        guard isEscape else { last = nil; return false }
        defer { last = now }
        guard let last, now - last <= Self.apart else { return false }
        return true
    }
}
