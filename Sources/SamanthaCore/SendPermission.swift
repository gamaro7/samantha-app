import Foundation

struct SendPermission {
    private struct Word { let text: String; var isCapital = false }

    private static let sending: Set<String> = ["send", "post", "submit"]
    private static let telling: Set<String> = ["tell", "ask", "message", "text", "email", "ping"]
    private static let answering: Set<String> = ["reply", "respond", "write", "answer"]
    private static let writing: Set<String> = ["write", "say", "type", "reply", "respond"]
    private static let messages: Set<String> = ["message", "reply", "post", "comment", "form", "email", "note", "text", "answer", "response", "draft", "tweet", "prompt"]
    private static let articles: Set<String> = ["a", "an", "the", "my", "this", "that"]
    private static let places: Set<String> = ["in", "on", "via", "through", "using"]
    private static let joining: Set<String> = ["and", "then", pause]
    private static let polite: Set<String> = ["please", "okay", "ok", "yes", "now", "just", "so", "and", "then", pause]
    private static let closing: Set<String> = ["please", "now", "thanks", pause]
    private static let money: Set<String> = ["money", "euro", "euros", "dollar", "dollars", "pound", "pounds", "cash", "bitcoin", "bucks", "cents"]
    private static let generic: Set<String> = ["app", "build", "code", "desktop", "microsoft", "the", "my"]
    private static let pause = "|"

    private let apps: [[String]]
    private let people: [[String]]
    private let channels: Set<Int>
    private var namedPeople: Set<Int> = []
    private var namedApp: Bool?

    static func isGiven(by said: String, places: [[String]], recipients: [String]) -> Bool {
        var permission = SendPermission(apps: places, recipients: recipients)
        return permission.reads(read(said)) && permission.isEnough
    }

    private init(apps: [[String]], recipients: [String]) {
        self.apps = apps.map { $0.filter { !Self.generic.contains($0) } }.filter { !$0.isEmpty }
        people = recipients.map { $0.contains("@") ? [] : Words.normalized($0) }
        channels = Set(recipients.indices.filter { recipients[$0].hasPrefix("#") })
    }

    private var isEnough: Bool {
        if people.count > 1 || !namedPeople.isEmpty { return namedPeople.count == people.count }
        return people.isEmpty ? namedApp != nil : namedApp == true
    }

    private static func read(_ said: String) -> [Word] {
        var words: [Word] = []
        let said = said.replacing(" dot ", with: ".").map { $0.isCurrencySymbol ? " money " : String($0) }.joined()
        for part in said.split(separator: /[,;:!?\n]|\.(?=\s|$)/) {
            let part = String(part)
            words += Words.tokens(part).map { Word(text: $0.word, isCapital: part[$0.range].first!.isUppercase) } + [Word(text: pause)]
        }
        while let last = words.last, closing.contains(last.text) { words.removeLast() }
        return words
    }

    private mutating func reads(_ all: [Word]) -> Bool {
        var words = all[...]
        Self.skipPolite(&words)
        if let first = words.first?.text, ["open", "launch"].contains(first) || Self.places.contains(first) {
            guard let end = words.firstIndex(where: { Self.joining.contains($0.text) }) else { return false }
            if Self.places.contains(first), !isApp(words[(words.startIndex + 1)..<end]) { return false }
            words = words[(end + 1)...]
            Self.skipPolite(&words)
        }
        guard let first = words.first?.text else { return false }
        if Self.sending.contains(first) { return sends(words.dropFirst()) }

        guard let end = words.indices.last(where: { i in
            i > words.startIndex && Self.sending.contains(words[i].text) && Self.joining.contains(words[i - 1].text)
        }), let tail = Self.afterThing(words[(end + 1)...]), isPlaces(tail) else { return false }
        return isMessage(words[..<(end - 1)])
    }

    private static func skipPolite(_ words: inout ArraySlice<Word>) {
        words = words.drop { polite.contains($0.text) }
        if words.count > 2, ["can", "could", "would", "will"].contains(words.first!.text), words[words.startIndex + 1].text == "you" {
            words = words.dropFirst(2).drop { polite.contains($0.text) }
        }
    }

    private mutating func isMessage(_ words: ArraySlice<Word>) -> Bool {
        guard let verb = words.first?.text else { return false }
        var rest = words.dropFirst()
        if Self.telling.contains(verb) {
            guard let name = name(atStartOf: rest) else { return false }
            return rest.dropFirst(name).contains { $0.text != Self.pause }
        }
        if Self.answering.contains(verb) {
            if rest.first?.text == "back" { rest = rest.dropFirst() }
            if rest.count > 2, Self.articles.contains(rest.first!.text), Self.messages.contains(rest[rest.startIndex + 1].text), rest[rest.startIndex + 2].text == "to" {
                rest = rest.dropFirst(2)
            }
            if rest.first?.text == "to" { return name(atStartOf: rest.dropFirst()) != nil }
        }
        guard Self.writing.contains(verb), !rest.isEmpty else { return false }
        return isText(rest)
    }

    private mutating func isText(_ words: ArraySlice<Word>) -> Bool {
        if words.count > 1, !Self.articles.contains(words.first!.text), Self.articles.contains(words[words.startIndex + 1].text) { return false }
        var i = words.startIndex
        while i < words.endIndex {
            let word = words[i]
            if Self.places.contains(word.text) {
                let name = words[(i + 1)...].prefix { !Self.places.contains($0.text) && !Self.joining.contains($0.text) }
                if isApp(name) { i = name.endIndex; continue }
            }
            let isStart = i == words.startIndex || words[i - 1].text == Self.pause
            if word.text == "to" || word.text == "for" || (word.isCapital && !isStart && word.text != "i" && !word.text.hasPrefix("i'")) { return false }
            i += 1
        }
        return true
    }

    private mutating func sends(_ words: ArraySlice<Word>) -> Bool {
        if let tail = Self.afterThing(words) { return isPlaces(tail) }
        if words.count > 3, Self.articles.contains(words.first!.text), Self.messages.contains(words[words.startIndex + 1].text) {
            return isPlaces(Self.beforeText(words.dropFirst(2)))
        }
        for count in 1...3 where words.count > count + 1 {
            let next = words[words.startIndex + count].text, after = words[words.startIndex + count + 1].text
            if Self.articles.contains(next), Self.messages.contains(after) {
                return name(atStartOf: words.prefix(count)) == count && isPlaces(Self.beforeText(words.dropFirst(count + 2)))
            }
        }
        guard words.allSatisfy({ !Self.money.contains($0.text) }),
            let to = words.lastIndex(where: { $0.text == "to" }), to > words.startIndex
        else { return false }
        return isPlaces(words[to...])
    }

    private static func afterThing(_ words: ArraySlice<Word>) -> ArraySlice<Word>? {
        guard let first = words.first?.text else { return nil }
        if words.count > 1, articles.contains(first), first != "a", first != "an", messages.contains(words[words.startIndex + 1].text) { return words.dropFirst(2) }
        return ["it", "this", "that"].contains(first) ? words.dropFirst() : nil
    }

    private static func beforeText(_ words: ArraySlice<Word>) -> ArraySlice<Word> {
        words.prefix { !["saying", "that", "about", pause].contains($0.text) }
    }

    private mutating func isPlaces(_ words: ArraySlice<Word>) -> Bool {
        var words = words
        while let first = words.first?.text {
            let rest = words.dropFirst(), end = rest.firstIndex { Self.places.contains($0.text) || $0.text == "to" } ?? rest.endIndex
            let name = rest[..<end]
            if first == "to" {
                for one in name.split(whereSeparator: { $0.text == "and" }) where self.name(atStartOf: one) != one.count { return false }
                if name.isEmpty { return false }
            } else {
                guard Self.places.contains(first), isApp(name) else { return false }
            }
            words = words[end...]
        }
        return true
    }

    private mutating func name(atStartOf words: ArraySlice<Word>) -> Int? {
        for count in (1...4).reversed() where count <= words.count {
            let name = words.prefix(count)
            let found = people.indices.filter { channels.contains($0) ? people[$0] == name.map(\.text) : Set(people[$0]).isSuperset(of: name.map(\.text)) }
            if found.count == 1 { namedPeople.insert(found[0]); return count }
            if found.isEmpty, isApp(name) { return count }
        }
        return nil
    }

    private mutating func isApp(_ words: ArraySlice<Word>) -> Bool {
        let name = words.filter { !Self.generic.contains($0.text) }
        guard !name.isEmpty, apps.contains(name.map(\.text)) else { return false }
        namedApp = name[0].isCapital
        return true
    }
}

extension Character {
    fileprivate var isCurrencySymbol: Bool { unicodeScalars.contains { $0.properties.generalCategory == .currencySymbol } }
}
