import Foundation

/// Knows when a profile is being spoken to.
public struct WakePhrase: Equatable, Sendable {
    public let profile: String
    /// Without spaces, because "hey Al Fred" and "hey Alfred" sound the same.
    private let phrases: Set<String>
    /// The name alone, with the same misspellings.
    let names: Set<String>
    /// The name, when it is long enough to recognise with one letter wrong.
    private let longName: [String]?
    private let saysHey: Bool

    /// What the transcriber makes of a quick "hey". Each was measured.
    private static let heys = ["hey", "ahey", "okay", "k", "tay", "tai", "a"]

    public init(_ profile: Profile) {
        self.profile = profile.id
        let own = Words.normalized(profile.wakePhrase), name = Words.normalized(profile.name)
        let spellings = [own] + profile.wakeVariants.map(Words.normalized)
        // "Hey Jervis" for "Hey Jarvis" also says that "Jervis" is Jarvis.
        let isNamed = own.count > name.count && own.suffix(name.count) == name[...]
        // "Hey Jarvis" can also wake a profile with another name.
        let greeting = isNamed ? Array(own.dropLast(name.count)) : own.count > 1 && own[0] == "hey" ? ["hey"] : []
        let names = Set(spellings.compactMap { spelling in
            guard !greeting.isEmpty, spelling.starts(with: greeting) else { return nil }
            return spelling.dropFirst(greeting.count).joined()
        } + [name.joined()])
        saysHey = greeting == ["hey"]
        phrases = Set(spellings.map { $0.joined() } + (saysHey ? Self.heys.flatMap { hey in names.map { hey + $0 } } : []))
        longName = name.joined().count >= 6 ? name.joined().map(String.init) : nil
        self.names = names
    }

    /// What was said after the wake phrase, empty when it was said alone. Nil when she wasn't called.
    /// The phrase counts only at the start of a sentence.
    public func request(in text: String) -> String? {
        let tokens = Words.tokens(text)
        for i in tokens.indices where i == 0 || text[tokens[i - 1].range.upperBound..<tokens[i].range.lowerBound].contains(where: { ".!?…".contains($0) }) {
            guard var end = wake(tokens[i...].map(\.word)) else { continue }
            // Said twice, when the first time seemed to go unnoticed.
            while let again = wake(tokens[(i + end)...].map(\.word)) { end += again }
            return Self.after(text[tokens[i + end - 1].range.upperBound...])
        }
        return nil
    }

    /// The text without her name at either end: "Samantha, stop" and "stop, Samantha" are both "stop".
    public func withoutName(_ text: String) -> String {
        let tokens = Words.tokens(text), words = tokens.map(\.word)
        if let end = wake(words) ?? match(words, names) { return Self.after(text[tokens[end - 1].range.upperBound...]) }
        for count in 1...3 where tokens.count > count && names.contains(tokens.suffix(count).map(\.word).joined()) {
            return text[..<tokens[tokens.count - count].range.lowerBound].trimmingCharacters(in: Self.gap)
        }
        return text
    }

    func isName(_ words: some Sequence<String>) -> Bool { names.contains(words.joined()) || isNearlyName(words.joined()) }

    private func isNearlyName(_ word: String) -> Bool {
        guard let longName else { return false }
        return Words.errors(expected: longName, heard: word.map(String.init)) <= 1
    }

    /// How many words at the start are the wake phrase.
    private func wake(_ words: [String]) -> Int? {
        if let count = match(words, phrases) { return count }
        return saysHey && words.count > 1 && words[0] == "hey" && isNearlyName(words[1]) ? 2 : nil
    }

    /// How many words at the start make up one of the phrases.
    private func match(_ words: [String], _ phrases: Set<String>) -> Int? {
        var joined = ""
        for (i, word) in words.prefix(6).enumerated() {
            joined += word
            if phrases.contains(joined) { return i + 1 }
        }
        return nil
    }

    private static let gap = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.!?…;:-–—"))

    /// The end keeps its punctuation, because a question mark matters.
    private static func after(_ text: Substring) -> String {
        String(text.drop { $0.unicodeScalars.allSatisfy(gap.contains) })
    }
}
