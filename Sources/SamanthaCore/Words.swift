import Foundation
import NaturalLanguage

public enum Words {
    package static let foreignGreetings: Set<String> = ["olá", "oi", "hola", "bonjour", "bonsoir", "hallo", "buongiorno", "ciao", "hoi", "hej"]
    private static let askingForWords = [["how", "do", "you", "say"], ["how", "do", "i", "say"], ["how", "to", "say"], ["translate"], ["word", "for"]]
    private static let languages = Set(["ar", "cs", "da", "de", "el", "es", "fi", "fr", "he", "hi", "hu", "id", "it", "ja", "ko", "nl", "no", "pl", "pt", "ro", "ru", "sv", "th", "tr", "uk", "vi", "zh"].compactMap { Locale(identifier: "en").localizedString(forLanguageCode: $0)?.lowercased() })
    private static let tooLongForAName = 5, wordsPerEnglishOne = 8
    private static let onlyEnglish = Set("""
        about across actually added afraid after again already always and another answer any anything appear appears are around ask asked asking asleep awake away back because been before behind being
        better brings brought but by called can't changed choice choose clear closed closes could couldn't course covered daily day degrees deleted did didn't doesn't doing don't done down each ends enough
        entirely every everything excellent favourite fill filling find finding first found from gently get getting gives goes gone good got great happily have he's hello help here here's hi his honestly
        hours how i'd i'll i'm i've instead into isn't it it's its itself just keep keeping keeps kept know last leaving left less let looks love make makes making maybe means might mind more morning most
        mostly moved moving my myself near nearly never next night noted nothing now off ones only opened opening ordered other out over own past paused perfect perfectly playing pressed properly queued
        quietly quit reach reaches read reading reads ready really renamed resumed resuming right saved say saying says search seeing send sent shall shorter should showed showing shown simply since
        skipped sleep some someone something speak speaking starting stay staying stays stopped such suggest sure switch switched taking talking tell telling than thank thanks that that's the their them
        then there there's these they they're things think this those though through tiny today told tomorrow tonight too touched try turned typed under until up useful usually very wait waiting want way
        we we're well were what what's when whenever where which whichever while who whole why with without won't words work working works worth would write writing written wrote year yes yesterday yet you
        you're your yours yourself one two three four five six seven eight nine ten eleven twelve twenty thirty forty number o'clock
        """.split(whereSeparator: \.isWhitespace).map(String.init))
    private static let shared: Set<String> = ["at", "for", "in", "is", "not", "of", "open", "was"]
    private static let sharing: Set<NLLanguage> = [.danish, .dutch, .german, .italian, .norwegian, .swedish]

    public static func isForeign(_ text: String, inReplyTo request: String) -> Bool {
        let foreign = foreignWords(in: text), asked = normalized(request)
        guard foreign > 0, !askingForWords.contains(where: { appears($0, in: asked) }) else { return false }
        if asked.contains(where: ["say", "teach"].contains), asked.contains(where: languages.contains) { return false }
        return foreign >= tooLongForAName || foreignWords(in: request) > 0
    }

    private static func foreignWords(in text: String) -> Int {
        let unquoted = text.replacing(/“[^”]*”?|«[^»]*»?|"[^"]*"?/, with: " ")
        let all = tokens(unquoted), words = all.prefix(1) + all.dropFirst().filter { !unquoted[$0.range.lowerBound].isUppercase && $0.word != "sir" }
        let nameless = words.map { unquoted[$0.range] }.joined(separator: " ")
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(nameless)
        var guesses = recognizer.languageHypotheses(withMaximum: 50)
        let english = guesses.removeValue(forKey: .english) ?? 0
        guard let first = words.first?.word, let likeliest = guesses.max(by: { $0.value < $1.value }),
            foreignGreetings.contains(first) || english < 0.05 && likeliest.value > 0.7
        else { return 0 }
        let isShared = sharing.contains(likeliest.key), englishOnes = words.count { onlyEnglish.contains($0.word) || !isShared && shared.contains($0.word) }
        return englishOnes * wordsPerEnglishOne < words.count ? words.count : 0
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

    static let thisMac: Set<String> = ["mac", "macbook", "computer", "laptop", "screen", "screens", "display", "displays", "monitor", "monitors"]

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
