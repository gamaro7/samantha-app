import Foundation

public struct WakePhrase: Equatable, Sendable {
    private let phrases: Set<String>
    let names: Set<String>
    private let longName: [String]?
    private let saysHey: Bool
    private let greeting: [String]
    private let greetingSound: [String]
    private let nameSounds: Set<[String]>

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
        self.greeting = greeting
        saysHey = greeting == ["hey"]
        phrases = Set(spellings.map { $0.joined() } + (saysHey ? Self.heys.flatMap { hey in names.map { hey + $0 } } : []))
        longName = name.joined().count >= 6 ? name.joined().map(String.init) : nil
        self.names = names
        greetingSound = greeting.flatMap(Words.sound)
        nameSounds = Set((greeting.isEmpty ? spellings.map { $0.joined() } : Array(names)).map(Words.sound)).filter { $0.count >= 4 }
    }

    public func request(in text: String, isUnfinished: Bool = false) -> String? {
        let tokens = Words.tokens(text)
        for i in tokens.indices where Self.opensSentence(i, tokens, text) {
            guard var end = wake(tokens[i...].map(\.word)) ?? soundsLikeWake(tokens[i...], in: text, isUnfinished) else { continue }
            while let again = wake(tokens[(i + end)...].map(\.word)) { end += again }
            return Self.after(text[tokens[i + end - 1].range.upperBound...])
        }
        return nil
    }

    public func isGreeted(in text: String) -> Bool {
        let tokens = Words.tokens(text)
        return !greeting.isEmpty && tokens.indices.contains { Self.opensSentence($0, tokens, text) && tokens[$0...].map(\.word).starts(with: greeting) }
    }

    public func isQuoted(in text: String) -> Bool {
        let tokens = Words.tokens(text)
        return request(in: text) == nil && tokens.indices.contains { i in
            let rest = tokens[i...], words = rest.map(\.word)
            guard !Self.opensSentence(i, tokens, text) else { return false }
            return wake(words) != nil || soundsLikeWake(rest, in: text, true) != nil || !greeting.isEmpty && words.starts(with: greeting)
        }
    }

    private static func opensSentence(_ i: Int, _ tokens: [(word: String, range: Range<String.Index>)], _ text: String) -> Bool {
        i == 0 || text[tokens[i - 1].range.upperBound..<tokens[i].range.lowerBound].contains { ".!?…".contains($0) }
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

    private func soundsLikeWake(_ tokens: ArraySlice<(word: String, range: Range<String.Index>)>, in text: String, _ isUnfinished: Bool) -> Int? {
        var words: [[String]] = []
        for (count, token) in zip(1..., tokens.prefix(4)) {
            words.append(Words.sound(token.word))
            let next = tokens.dropFirst(count).first?.range.lowerBound
            let hasPauseMark = text[token.range.upperBound..<(next ?? text.endIndex)].contains { ",.!?…;:".contains($0) }
            let isPaused = next == nil ? !isUnfinished : hasPauseMark
            if isPaused, isCall(words) { return count }
        }
        return nil
    }

    private func isCall(_ words: [[String]]) -> Bool {
        (greetingSound.isEmpty ? 0..<1 : 1..<words.count).contains { split in
            nameSounds.contains(Array(words[split...].joined())) && Words.errors(expected: greetingSound, heard: Array(words[..<split].joined())) <= 1
        }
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
