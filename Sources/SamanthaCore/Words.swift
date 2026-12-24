import Foundation
import NaturalLanguage

public enum Words {
    package static let foreignGreetings: Set<String> = ["olá", "oi", "hola", "bonjour", "bonsoir", "hallo", "buongiorno", "ciao", "hoi", "hej"]

    public static func isForeign(_ text: String) -> Bool {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let guesses = recognizer.languageHypotheses(withMaximum: 50)
        return guesses[.english, default: 0] < 0.01 && guesses.values.contains { $0 > 0.7 }
    }

    static func tokens(_ text: String) -> [(word: String, range: Range<String.Index>)] {
        var found: [(String, Range<String.Index>)] = []
        var start: String.Index?
        func close(_ end: String.Index) {
            defer { start = nil }
            guard var first = start else { return }
            var last = end
            while first < last, isApostrophe(text[first]) { first = text.index(after: first) }
            while first < last, isApostrophe(text[text.index(before: last)]) { last = text.index(before: last) }
            if first < last { found.append((text[first..<last].lowercased().replacing("’", with: "'"), first..<last)) }
        }
        for i in text.indices {
            let character = text[i]
            if character.isLetter || character.isNumber || isApostrophe(character) {
                if start == nil { start = i }
            } else {
                close(i)
            }
        }
        close(text.endIndex)
        return found
    }

    private static func isApostrophe(_ character: Character) -> Bool { character == "'" || character == "’" }

    public static func normalized(_ text: String) -> [String] { tokens(text).map(\.word) }

    static let politely: Set<String> = ["can", "could", "would", "will", "may"]
    private static let softeners: Set<String> = ["please", "just", "now"]
    static let politeEndings = [["for", "me"], ["please"], ["right", "now"], ["now"]]

    static func withoutPoliteOpening(_ words: ArraySlice<String>) -> ArraySlice<String> {
        var words = words
        while words.count > 1 {
            if softeners.contains(words[words.startIndex]) {
                words.removeFirst()
            } else if words.count > 2, politely.contains(words[words.startIndex]), words[words.startIndex + 1] == "you" {
                words.removeFirst(2)
            } else {
                break
            }
        }
        return words
    }

    static func withoutPoliteness(_ words: ArraySlice<String>) -> ArraySlice<String> {
        var words = withoutPoliteOpening(words)
        while let ending = politeEndings.first(where: { words.count > $0.count && Array(words.suffix($0.count)) == $0 }) { words.removeLast(ending.count) }
        return words
    }

    static func firstIndex(of phrase: [String], in words: [String]) -> Int? {
        phrase.isEmpty ? nil : words.indices.first { words[$0...].starts(with: phrase) }
    }

    public static func place(of name: String, among titles: [String]) -> Int? {
        let wanted = normalized(name)
        return titles.firstIndex(of: name) ?? titles.firstIndex { !wanted.isEmpty && normalized($0) == wanted }
    }

    package static func appears(_ phrase: [String], in words: [String]) -> Bool { firstIndex(of: phrase, in: words) != nil }

    public static func errors(expected: [String], heard: [String]) -> Int {
        var row = Array(0...heard.count)
        for (i, word) in expected.enumerated() {
            var diagonal = row[0]
            row[0] = i + 1
            for (j, other) in heard.enumerated() {
                let cost = min(row[j + 1] + 1, row[j] + 1, diagonal + (word == other ? 0 : 1))
                diagonal = row[j + 1]
                row[j + 1] = cost
            }
        }
        return row[heard.count]
    }

    static func sound(_ word: String) -> [String] {
        let letters = Array(word.folding(options: .diacriticInsensitive, locale: nil).lowercased().filter { $0.isASCII && $0.isLetter })
        var sound: [String] = []
        func add(_ symbol: String) { if sound.last != symbol { sound.append(symbol) } }
        for (i, letter) in letters.enumerated() {
            let next = letters.indices.contains(i + 1) ? letters[i + 1] : nil
            switch letter {
            case "a", "e", "i", "o", "u": add("a")
            case "y", "j": add(next.map { "aeiou".contains($0) } == true ? "j" : "a")
            case "h": break
            case "p": add(next == "h" ? "f" : "p")
            case "c": add(next.map { "eiy".contains($0) } == true ? "s" : "k")
            case "q": add("k")
            case "x": add("k"); add("s")
            case "z": add("s")
            case "v": add("b")
            default: add(String(letter))
            }
        }
        return sound
    }

    static func number(_ words: some Sequence<String>) -> Int? {
        var words = Array(words)
        if words.count == 1, let digits = Int(words[0]) { return digits >= 0 ? digits : nil }
        if words.starts(with: ["a", "hundred"]) { words[0] = "one" } else if words.first == "hundred" { words.insert("one", at: 0) }
        var total = 0
        if words.count > 1, words[1] == "hundred", let hundreds = units[words[0]], (1...9).contains(hundreds) {
            total = hundreds * 100
            words.removeFirst(2)
            if words.isEmpty { return total }
            if words.count > 1, words[0] == "and" { words.removeFirst() }
        }
        switch words.count {
        case 1: return (units[words[0]] ?? tens[words[0]]).map { total + $0 }
        case 2:
            guard let ten = tens[words[0]], let unit = units[words[1]], (1...9).contains(unit) else { return nil }
            return total + ten + unit
        default: return nil
        }
    }

    static var numberWords: [String] { Array(units.keys) + Array(tens.keys) }

    static func digit(_ word: String) -> Int? { units[word].flatMap { $0 < 10 ? $0 : nil } }

    private static let units = Dictionary(uniqueKeysWithValues: [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
        "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
    ].enumerated().map { ($1, $0) })
    private static let tens = ["twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90]
}

extension String {
    package func cut(to limit: Int) -> String { count > limit ? String(prefix(limit - 1)) + "…" : self }
}
