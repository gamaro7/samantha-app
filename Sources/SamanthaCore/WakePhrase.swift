import Foundation

public struct WakePhrase: Equatable, Sendable {
    private let phrases: Set<String>
    let names: Set<String>
    private let longName: [String]?
    private let saysHey: Bool

    private static let heys = ["hey", "ahey", "okay", "k", "tay", "tai", "a"]

    public init(_ profile: Profile) {
        let own = Words.normalized(profile.wakePhrase), name = Words.normalized(profile.name)
        let spellings = [own] + profile.wakeVariants.map(Words.normalized)
        let isNamed = own.count > name.count && own.suffix(name.count) == name[...]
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

    public func request(in text: String) -> String? {
        let tokens = Words.tokens(text)
        for i in tokens.indices where i == 0 || text[tokens[i - 1].range.upperBound..<tokens[i].range.lowerBound].contains(where: { ".!?…".contains($0) }) {
            guard var end = wake(tokens[i...].map(\.word)) else { continue }
            while let again = wake(tokens[(i + end)...].map(\.word)) { end += again }
            return Self.after(text[tokens[i + end - 1].range.upperBound...])
        }
        return nil
    }

    public func withoutName(_ text: String) -> String {
        let tokens = Words.tokens(text), words = tokens.map(\.word)
        if let end = wake(words) ?? match(words, names) { return Self.after(text[tokens[end - 1].range.upperBound...]) }
        for count in 1...3 where tokens.count > count && names.contains(tokens.suffix(count).map(\.word).joined()) {
            return text[..<tokens[tokens.count - count].range.lowerBound].trimmingCharacters(in: Self.gap)
        }
        return text
    }

    public func isNamed(in text: String) -> Bool {
        let words = Words.normalized(text)
        return words.indices.contains { start in (1...3).contains { start + $0 <= words.count && isName(words[start..<start + $0]) } }
    }

    func isName(_ words: some Sequence<String>) -> Bool { names.contains(words.joined()) || isNearlyName(words.joined()) }

    private func isNearlyName(_ word: String) -> Bool {
        guard let longName else { return false }
        return Words.errors(expected: longName, heard: word.map(String.init)) <= 1
    }

    private func wake(_ words: [String]) -> Int? {
        if let count = match(words, phrases) { return count }
        return saysHey && words.count > 1 && words[0] == "hey" && isNearlyName(words[1]) ? 2 : nil
    }

    private func match(_ words: [String], _ phrases: Set<String>) -> Int? {
        var joined = ""
        for (i, word) in words.prefix(6).enumerated() {
            joined += word
            if phrases.contains(joined) { return i + 1 }
        }
        return nil
    }

    private static let gap = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.!?…;:-–—"))

    private static func after(_ text: Substring) -> String {
        String(text.drop { $0.unicodeScalars.allSatisfy(gap.contains) })
    }
}
