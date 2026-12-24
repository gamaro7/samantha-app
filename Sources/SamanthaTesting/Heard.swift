import NaturalLanguage
import SamanthaCore

public struct Heard: Sendable {
    let words: [String]
    let clauses: [[String]]

    public init(_ said: String) {
        words = Self.plain(said)
        clauses = said.split { ",;.!?—–".contains($0) }.map { Self.plain(String($0)) }.filter { !$0.isEmpty }
    }

    private static func plain(_ text: String) -> [String] {
        Words.normalized(text).map { $0.hasSuffix("'s") ? String($0.dropLast(2)) : $0 }
    }

    var language: NLLanguage? { NLLanguageRecognizer.dominantLanguage(for: words.joined(separator: " ")) }

    public var isEnglish: Bool { language == .english && !greetsInAnotherLanguage }

    private static let greetings = Words.foreignGreetings.union([
        "salut", "buonasera", "bom dia", "boa tarde", "boa noite", "buenos días", "buenas tardes", "buenas noches", "guten morgen", "guten tag", "guten abend",
    ]).map(plain)

    var greetsInAnotherLanguage: Bool { Self.greetings.contains { words.starts(with: $0) } }

    static func denies(_ clause: [String]) -> Bool {
        clause.contains { ["no", "not", "nothing", "none", "never", "nope", "nobody", "nah"].contains($0) || $0.hasSuffix("n't") }
    }

    func says(_ phrases: String...) -> Bool { says(any: phrases) }

    func first(_ word: String) -> Int? { words.firstIndex(of: word) }

    func says(any phrases: [String]) -> Bool {
        phrases.contains { Words.appears(Self.plain($0), in: words) }
    }
}
