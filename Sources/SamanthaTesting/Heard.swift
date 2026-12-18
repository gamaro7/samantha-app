import SamanthaCore

public struct Heard: Sendable {
    public let words: [String]

    public init(_ said: String) { words = Words.normalized(said) }

    public func says(_ phrases: String...) -> Bool { says(any: phrases) }

    public func first(_ word: String) -> Int? { words.firstIndex(of: word) }

    public func says(any phrases: [String]) -> Bool {
        phrases.contains { phrase in
            let wanted = Words.normalized(phrase)
            guard !wanted.isEmpty, wanted.count <= words.count else { return false }
            return (0...(words.count - wanted.count)).contains { Array(words[$0..<($0 + wanted.count)]) == wanted }
        }
    }
}
