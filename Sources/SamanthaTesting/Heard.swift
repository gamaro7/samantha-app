import SamanthaCore

public struct Heard: Sendable {
    public let words: [String]
    public let clauses: [[String]]

    public init(_ said: String) {
        words = Self.plain(said)
        clauses = said.split { ",;.!?—–".contains($0) }.map { Self.plain(String($0)) }.filter { !$0.isEmpty }
    }

    private static func plain(_ text: String) -> [String] {
        Words.normalized(text).map { $0.hasSuffix("'s") ? String($0.dropLast(2)) : $0 }
    }

    public static func denies(_ clause: [String]) -> Bool {
        clause.contains { ["no", "not", "nothing", "none", "never", "nope", "nobody", "nah"].contains($0) || $0.hasSuffix("n't") }
    }

    public func says(_ phrases: String...) -> Bool { says(any: phrases) }

    public func first(_ word: String) -> Int? { words.firstIndex(of: word) }

    public func says(any phrases: [String]) -> Bool {
        phrases.contains { phrase in
            let wanted = Self.plain(phrase)
            guard !wanted.isEmpty, wanted.count <= words.count else { return false }
            return (0...(words.count - wanted.count)).contains { Array(words[$0..<($0 + wanted.count)]) == wanted }
        }
    }
}
