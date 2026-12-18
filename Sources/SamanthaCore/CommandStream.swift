import Foundation

public struct CommandStream: Sendable {
    public enum Event: Equatable, Sendable {
        case sentence(String)
        case action(Action)
        case refused(CommandParser.Refusal)
    }

    private var line = ""
    private var spoken = 0

    public init() {}

    public mutating func add(_ text: String) -> [Event] {
        var events: [Event] = []
        for character in text {
            if character.isNewline {
                events += finishLine()
            } else {
                line.append(character)
            }
        }
        if let arriving = Self.arrivingSpeech(line) {
            events += sentences(in: arriving, complete: false)
        }
        return events
    }

    public mutating func finish() -> [Event] { finishLine() }

    private mutating func finishLine() -> [Event] {
        defer { line = ""; spoken = 0 }
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        switch CommandParser.parse(trimmed) {
        case .success(.say(let text)): return sentences(in: text, complete: true) + [.action(.say(text))]
        case .success(let action): return [.action(action)]
        case .failure(let refusal): return [.refused(refusal)]
        }
    }

    private mutating func sentences(in text: String, complete: Bool) -> [Event] {
        let characters = Array(text)
        var events: [Event] = []
        func take(to end: Int) {
            let sentence = String(characters[spoken..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty { events.append(.sentence(sentence)) }
            spoken = end
        }
        var i = spoken
        while i < characters.count {
            if Self.endsSentence(characters, at: i, from: spoken) { take(to: i + 1) }
            i += 1
        }
        if complete, spoken < characters.count { take(to: characters.count) }
        return events
    }

    private static let abbreviations: Set<String> = [
        "mr", "mrs", "ms", "dr", "prof", "st", "vs", "etc", "no", "e.g", "i.e", "approx", "jr", "sr",
    ]

    private static func endsSentence(_ text: [Character], at i: Int, from start: Int) -> Bool {
        guard ".!?…".contains(text[i]), i + 1 < text.count, text[i + 1].isWhitespace else { return false }
        guard text[i] == "." else { return true }
        let word = String(text[start..<i].reversed().prefix { !$0.isWhitespace }.reversed())
            .trimmingCharacters(in: CharacterSet(charactersIn: "(\"'“‘"))
        return !abbreviations.contains(word.lowercased()) && !(word.count == 1 && word.first!.isUppercase && word != "I")
    }

    private static func arrivingSpeech(_ line: String) -> String? {
        let start = line.drop { $0 == " " }
        guard start.hasPrefix("say \"") else { return nil }
        var raw = "\""
        var rest = Substring(start.dropFirst(5))
        while let character = rest.first {
            if character == "\"" { return nil }
            guard character == "\\" else { raw.append(character); rest.removeFirst(); continue }
            let length = rest.dropFirst().first == "u" ? 6 : 2
            guard rest.count >= length else { break }
            let escape = rest.prefix(length)
            if length == 6, let code = Int(escape.dropFirst(2), radix: 16), (0xD800..<0xDC00).contains(code) {
                guard rest.count >= 12 else { break }
                raw += rest.prefix(12)
                rest = rest.dropFirst(12)
                continue
            }
            raw += escape
            rest = rest.dropFirst(length)
        }
        return try? JSONDecoder().decode(String.self, from: Data((raw + "\"").utf8))
    }
}
