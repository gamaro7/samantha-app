import Foundation

public struct WorkLimits: Sendable {
    public static let rounds = 25, time = Duration.seconds(5 * 60), sameFailure = 3, failuresBeforeThinking = 2

    public let allowedRounds: Int, allowedTime: Duration
    private var rounds = 0, failedRounds = 0, time = Duration.zero
    private var failures: [String: Int] = [:]

    public init(rounds: Int = Self.rounds, time: Duration = Self.time) { (allowedRounds, allowedTime) = (rounds, time) }

    public mutating func ended(_ failure: String?, took: Duration) {
        rounds += 1
        time += took
        if let failure {
            failedRounds += 1
            failures[failure, default: 0] += 1
        }
    }

    public var isReached: Bool { rounds >= allowedRounds || time >= allowedTime || keepsFailing }

    public var keepsFailing: Bool { failures.values.contains { $0 >= Self.sameFailure } }

    public var needsThinking: Bool { failedRounds >= Self.failuresBeforeThinking }
}

public enum RequestKind {
    private static let openings = Words.politely.union([
        "please", "you", "now", "just", "okay", "ok", "and", "then", "also", "i", "want", "need", "to", "let's", "lets", "go", "ahead", "help", "me",
        "so", "um", "uh", "well", "oh", "alright", "right", "hey",
    ])
    private static let verbs: Set<String> = [
        "open", "click", "press", "type", "write", "scroll", "select", "choose", "pick", "send", "reply", "respond", "fill", "search", "find", "play", "pause", "close",
        "move", "drag", "copy", "paste", "save", "create", "make", "add", "delete", "remove", "rename", "export", "print", "set", "turn", "switch", "toggle", "change",
        "put", "show", "read", "summarize", "summarise", "draft", "book", "buy", "order", "check", "look", "run", "enter", "submit", "post", "download", "upload",
        "attach", "archive", "mark", "sort", "filter", "reload", "refresh", "maximize", "minimize", "arrange", "use", "log", "sign", "compose", "edit", "fix", "convert",
        "schedule", "start", "stop", "enable", "disable", "unsubscribe", "replace", "insert", "circle", "point", "highlight", "bring", "raise", "lower",
        "increase", "decrease", "reduce", "mute", "unmute", "skip", "slide", "seek", "jump", "rewind", "scrub",
    ]
    private static let places: Set<String> = [
        "screen", "page", "window", "tab", "here", "button", "website", "site", "app", "document", "email", "mail", "message", "file", "folder", "article",
        "selected", "selection", "cursor", "spreadsheet", "conversation", "field", "menu", "this", "these", "safari", "chrome", "finder",
        "whatsapp", "imessage", "slack", "telegram", "discord", "gmail", "outlook", "inbox", "chat", "chats", "calendar", "reminders", "spotify",
        "firefox", "xcode", "facetime", "notification", "notifications",
    ]

    public static func needsScreen(_ request: String) -> Bool {
        let words = Words.normalized(request)
        if words.starts(with: ["tell", "me"]) || words.starts(with: ["what", "does"]) && !words.contains(where: places.contains) { return false }
        if ["tell", "ask", "message"].contains(words.first) { return true }
        if clauses(of: request).contains(where: { $0.first { !openings.contains($0) }.map(verbs.contains) == true }) { return true }
        return words.contains(where: places.contains)
    }

    private static let fillers = openings.union(["hi", "hello", "sorry", "hmm", "hm", "like", "yes", "yeah", "sure", "i'd", "quickly"]).subtracting(["go"])
    private static let acting = verbs.subtracting(["show", "read", "summarize", "summarise", "check", "look", "order"])
        .union([
            "go", "visit", "watch", "listen", "join", "follow", "subscribe", "share", "call", "text", "email", "ask", "quit", "exit", "publish", "merge", "push",
            "deploy", "install", "accept", "approve", "allow", "confirm", "continue", "agree", "invite", "forward", "comment", "block", "connect",
            "do", "try", "finish", "keep", "redo", "undo", "restart", "shut", "message", "ping", "answer", "tap", "hit", "launch", "let", "tell", "say",
        ])
    private static let unlessAsking: Set<String> = ["tell", "let", "find", "try"]
    private static let placeLeads: Set<String> = ["in", "on", "at"]
    private static let notAPlace: Set<String> = [
        "your", "my", "our", "their", "his", "her", "this", "that", "general", "theory", "balance", "fact", "short", "particular", "any", "other",
    ]
    private static let questionStarts: Set<String> = ["what", "why", "how", "which", "who", "where", "when", "hypothetically", "theoretically", "suppose", "imagine"]
    private static let beforeQuestions = leads.union(["please", "well", "oh", "no"])
    private static let questionVerbs = Words.politely.union(["is", "are", "was", "were", "does", "did", "has", "have", "should", "shall"])
    private static let doneThings: Set<String> = ["it", "that", "this", "so", "again"]
    private static let askingNext: Set<String> = [
        "me", "us", "what", "how", "why", "who", "where", "when", "if", "whether", "about", "out", "to", "you", "i", "we", "they", "these", "those", "not",
    ]

    public static func onlyAsks(_ request: String) -> Bool { !sentences(of: request).contains(where: isOrdered) }

    static func asks(_ word: String) -> Bool { questionStarts.contains(String(word.prefix { $0 != "'" })) }

    static func isQuestion(_ clause: [String]) -> Bool {
        let words = clause.drop(while: beforeQuestions.contains)
        guard let first = words.first, let next = words.dropFirst().first else { return false }
        return asks(first) || (first == "do" ? ["i", "you", "we", "they"].contains(next) : questionVerbs.contains(String(first.prefix { $0 != "'" })) && next != "do")
    }

    private static func sentences(of text: String) -> [String] { text.matches(of: /[^!?;\n]+?(?:[!?;\n]|\.(?=\s|$)|$)/).map { String($0.output) } }

    private static func isOrdered(_ sentence: String) -> Bool {
        let clauses = clauses(of: sentence)
        guard sentence.hasSuffix("?") else { return isOrder(clauses) }
        return [clauses[...], clauses.drop(while: isLeadIn)].contains { part in
            let start = Array(part.joined()).drop { fillers.contains($0) && !Words.politely.contains($0) }
            guard let first = start.first, Words.politely.contains(first), start.dropFirst().first == "you" else { return false }
            return acts(start.dropFirst(2))
        }
    }

    static let pressing: Set<String> = ["click", "press", "tap", "hit"]
    private static let negations: Set<String> = [
        "no", "not", "don't", "dont", "never", "without", "nor", "can't", "cant", "won't", "wont", "shouldn't", "wait", "stop", "cancel",
    ]

    static func orders(_ request: String) -> [[String]] {
        sentences(of: request).filter(isOrdered).flatMap(wishes).compactMap(command)
    }

    private static func wishes(in sentence: String) -> [ArraySlice<String>] {
        clauses(of: sentence).flatMap { $0.prefix { !negations.contains($0) }.split { $0 == "and" || $0 == "then" } }
    }

    private static let turning: Set<String> = ["turn", "switch", "put", "set", "leave", "keep"]
    private static let disabling: Set<String> = ["enable", "disable", "activate", "deactivate", "silence", "mute", "unmute", "stop"]
    private static let dictating: Set<String> = ["type", "write", "say", "tell", "text", "message", "email", "reply", "send", "post", "dictate"]

    private static func ownWords(of label: String) -> [String] { Words.normalized(label).filter { $0.count >= 3 && !small.contains($0) || $0.allSatisfy(\.isNumber) } }

    public static func says(any stems: [String], in request: String) -> Bool {
        sentences(of: request).flatMap(wishes).contains { $0.contains { stems.contains(where: $0.hasPrefix) } }
    }

    private static let itself: Set<String> = ["it", "up", "yourself", "everything", "all", "down"]

    static func says(any stems: [String], ofThisMac request: String) -> Bool {
        sentences(of: request).flatMap(wishes).contains { wish in
            wish.indices.contains { at in
                stems.contains(where: wish[at].hasPrefix) && (wish[(at + 1)...].first.map(itself.contains) == true || !Words.thisMac.isDisjoint(with: wish))
            }
        }
    }

    static func isDistinct(_ option: String) -> Bool { ownWords(of: option).count { !$0.allSatisfy(\.isNumber) } > 1 }

    public static func mentions(_ label: String, in request: String) -> Bool {
        let wanted = stems(ownWords(of: label))
        return !wanted.isEmpty && wanted.isSubset(of: stems(Words.normalized(request)))
    }

    static func names(_ label: String, in request: String) -> Bool {
        let wanted = stems(ownWords(of: label))
        guard !wanted.isEmpty, !label.contains(where: modifierKeys.contains) || request.localizedStandardContains(label) else { return false }
        return sentences(of: request).filter(isOrdered).contains { sentence in
            clauses(of: sentence).contains { wanted.isSubset(of: stems($0.prefix { !negations.contains($0) && !dictating.contains($0) })) }
        }
    }

    static func switches(_ name: String, in request: String) -> Bool {
        isDistinct(name) || sentences(of: request).flatMap(clauses).flatMap { $0.split { ["and", "then"].contains($0) } }.contains { part in
            stems(ownWords(of: name)).isSubset(of: stems(part)) && (part.contains(where: disabling.contains) || part.contains(where: turning.contains) && part.contains { ["on", "off"].contains($0) })
        }
    }

    static func orders(any wanted: [[String]], in request: String) -> Bool {
        sentences(of: request).filter(isOrdered).flatMap(clauses).contains { clause in
            let order = Array(clause.prefix { !negations.contains($0) && !dictating.contains($0) })
            return wanted.contains { Words.appears($0, in: order) }
        }
    }

    private static let siteLeads: Set<String> = ["to", "open", "visit", "on", "at", "search", "check", "try", "browse", "use", "using"]

    static func names(site brand: String, in request: String) -> Bool {
        let words = Words.tokens(request), brand = brand.replacing("-", with: "")
        func isCapital(_ i: Int) -> Bool { request[words[i].range].first?.isUppercase == true }
        func goesOn(at i: Int) -> Bool {
            isCapital(i) && !siteLeads.contains(words[i].word) && request[words[i].range.upperBound..<words[i + 1].range.lowerBound].allSatisfy(\.isWhitespace)
        }
        return brand.count >= 3 && words.indices.contains { i in
            var name = "", start = i
            guard isCapital(i), words[i...].contains(where: { name += $0.word; return name.count >= brand.count }), name == brand else { return false }
            while start > 0, goesOn(at: start - 1) { start -= 1 }
            return words[..<start].reversed().drop { ["the", "my"].contains($0.word) }.first.map { siteLeads.contains($0.word) } == true
        }
    }

    private static let writing: Set<String> = ["send", "reply", "respond", "answer", "write", "say", "forward", "email", "message", "text", "post", "compose", "draft"]
    private static let telling: Set<String> = ["tell", "text", "message", "email", "ping", "ask"]
    private static let determiners: Set<String> = ["the", "a", "an", "my", "our", "your", "their", "his", "this", "that", "these", "those", "some", "any"]
    private static let betweenNames: Set<String> = ["the", "a", "an", "my", "our", "all", "each", "every", "both", "of", "from", "by"]
    private static let written: Set<String> = [
        "email", "emails", "mail", "mails", "message", "messages", "text", "texts", "thread", "threads", "chat", "chats", "conversation", "comment", "comments", "post", "posts", "review", "reviews",
        "question", "questions", "one", "ones", "request", "requests", "invitation", "invite", "note", "notes", "reply",
    ]
    private static let leadsOn: Set<String> = ["to", "via", "using", "if", "because", "before", "after"]
    private static let nobody: Set<String> = written.union([
        "it", "this", "that", "these", "those", "them", "him", "her", "me", "us", "you", "myself", "everyone", "everybody", "all", "both", "anyone", "someone", "people", "group", "groups", "team", "channel",
        "list", "last", "first", "second", "third", "latest", "newest", "oldest", "new", "old", "next", "previous", "other", "others", "same", "top", "unread", "recent", "agent", "assistant", "ai", "bot",
    ])

    static func people(in request: String) -> Set<[String]> {
        sentences(of: request).filter(isOrdered).reduce(into: []) { people, sentence in
            let words = Words.tokens(sentence)
            func isCapital(_ i: Int) -> Bool { sentence[words[i].range].first?.isUppercase == true && words[i].word.prefix { $0 != "'" } != "i" }
            func isCut(before i: Int) -> Bool { sentence[words[i - 1].range.upperBound..<words[i].range.lowerBound].contains { !$0.isWhitespace && !"@.".contains($0) } }
            func plain(_ word: String) -> String { word.folding(options: .diacriticInsensitive, locale: nil) }
            func named(from start: Int) -> Set<[String]> {
                var i = start, person = 0, all: [(word: String, isCapital: Bool, person: Int)] = []
                while i < words.count {
                    let word = words[i].word
                    if i > start, isCut(before: i) { if isCapital(i) { person += 1 } else { break } }
                    if i > start, sentence[..<words[i].range.lowerBound].hasSuffix("@") { i += 1; while i < words.count, sentence[..<words[i].range.lowerBound].hasSuffix(".") { i += 1 }; continue }
                    if word == "and" {
                        guard i + 1 < words.count, isCapital(i + 1) else { break }
                        person += 1
                    } else if determiners.contains(word), !all.isEmpty {
                        break
                    } else if !betweenNames.contains(word) {
                        guard isCapital(i) || i == start && nobody.contains(word) || !small.contains(word) && !placeLeads.contains(word) && !leadsOn.contains(word) else { break }
                        let isOwner = word.hasSuffix("'s")
                        if !isOwner || i + 1 < words.count && written.contains(words[i + 1].word) { all.append((isOwner ? String(word.dropLast(2)) : word, isCapital(i), person)) }
                    }
                    i += 1
                }
                all.removeAll { nobody.contains($0.word) || places.contains($0.word) }
                let capitals = all.filter(\.isCapital)
                return Set(Dictionary(grouping: capitals.isEmpty ? all : capitals, by: \.person).values.map { $0.map { plain($0.word) } })
            }
            for i in words.indices.dropLast() {
                let word = words[i].word, next = words[i + 1].word, isStart = i == 0 || isCut(before: i) || fillers.contains(words[i - 1].word)
                if word == "to", words[..<i].contains(where: { writing.contains($0.word) }), isCapital(i + 1) || !verbs.contains(next) && !acting.contains(next) { people.formUnion(named(from: i + 1)) }
                if telling.contains(word), isStart, !determiners.contains(next) { people.formUnion(named(from: i + 1)) }
                if ["send", "forward", "write"].contains(word), isStart, !determiners.contains(next), !nobody.contains(next), !places.contains(next), !next.hasSuffix("'s"),
                    isCapital(i + 1) || i + 2 < words.count && determiners.contains(words[i + 2].word) {
                    people.insert([plain(next)])
                }
            }
        }
    }

    static func stems(_ words: some Sequence<String>) -> Set<String> {
        var stems: Set<String> = [], rest = Array(words)[...]
        while let word = rest.popFirst() {
            if let next = rest.first, let number = Words.number([word, next]) {
                rest.removeFirst()
                stems.insert(String(number))
            } else {
                stems.insert(Words.number([word]).map(String.init) ?? stem(word))
            }
        }
        return stems
    }

    private static func stem(_ word: String) -> String {
        if word.count > 5, word.hasSuffix("ing") { return String(word.dropLast(3)) }
        if word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") { return String(word.dropLast()) }
        return word
    }

    static func command(_ words: ArraySlice<String>) -> [String]? {
        let words = words.drop(while: fillers.contains)
        guard let verb = words.first, acting.contains(verb) else { return nil }
        return Array(pressing.contains(verb) ? words.dropFirst() : words)
    }

    static func places(in clause: [String]) -> [String] {
        zip(clause, clause.dropFirst()).filter { ["in", "on"].contains($0.0) && $0.1.allSatisfy(\.isLetter) && !notAPlace.union(["the", "a", "an"]).contains($0.1) }.map(\.1)
    }

    private static func clauses(of text: String) -> [[String]] {
        let characters = Array(text)
        let breaks = characters.indices.filter { i in
            characters[i] == "," && !(i > 0 && i + 1 < characters.count && characters[i - 1].isNumber && characters[i + 1].isNumber)
        }
        return zip([-1] + breaks, breaks + [characters.count]).map { Words.normalized(String(characters[($0 + 1)..<$1])) }
    }

    private static let modifierKeys: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]

    private static func isOrder(_ clauses: [[String]]) -> Bool { !clauses.allSatisfy(isLeadIn) }

    private static func isLeadIn(_ words: [String]) -> Bool {
        let content = words.filter { !fillers.contains($0) || Words.politely.contains($0) }
        if content.isEmpty { return true }
        if content.count == 1 { return !questionStarts.contains(content[0]) }
        return words.count <= 4 && placeLeads.contains(words[0]) && !notAPlace.contains(words[1])
    }

    private static func acts(_ clause: ArraySlice<String>) -> Bool {
        let words = clause.drop(while: fillers.contains)
        guard let first = words.first, acting.contains(first) else { return false }
        let next = words.dropFirst().first
        switch first {
        case "do": return next.map(doneThings.contains) == true
        case "go": return next.map { !["through", "over"].contains($0) } ?? true
        default: return !unlessAsking.contains(first) || next.map(askingNext.contains) != true
        }
    }

    private static let promises: [[String]] = [
        ["i'll"], ["i", "will"], ["let", "me"], ["i'm", "going", "to"], ["on", "it"], ["right", "away"], ["coming", "right", "up"],
        ["one", "moment"], ["just", "a", "moment"], ["give", "me", "a"], ["opening"], ["checking"], ["looking"], ["sending"],
    ]

    private static let leads: Set<String> = ["sure", "okay", "ok", "alright", "right", "so", "now", "yes", "yeah", "i'm", "and", "then", "just", "still"]
    private static let doingOnScreen: Set<String> = [
        "scrolling", "clicking", "pressing", "typing", "searching", "switching", "closing", "selecting", "pasting", "copying", "dragging", "tapping", "navigating",
    ]

    public static func promises(_ spoken: String) -> Bool {
        let words = Words.normalized(spoken)
        return promises.contains { Words.appears($0, in: words) } || words.first { !leads.contains($0) }.map(doingOnScreen.contains) == true
    }

    private static let small: Set<String> = [
        "the", "and", "but", "for", "from", "with", "that", "this", "these", "those", "there", "here", "what", "when", "where", "which", "who", "how",
        "you", "your", "yours", "i'm", "i'll", "i've", "i'd", "it's", "its", "his", "her", "him", "she", "they", "them", "our", "out", "into", "onto",
        "about", "some", "any", "all", "can", "could", "would", "will", "should", "please", "just", "now", "then", "also", "again", "too", "very",
        "say", "says", "saying", "said", "that's", "let's", "lets", "one", "get", "got", "are", "was", "were", "been", "have", "has", "had", "does", "not",
        "don't", "okay", "hey", "thanks", "thank", "today", "tonight", "tomorrow", "yesterday", "something", "thing", "things",
    ]
    private static let asking: Set<String> = ["tell", "text", "message", "ask", "write"]

    private static let everyday = fillers.union([
        "good", "great", "nice", "cool", "fine", "bad", "better", "best", "funny", "love", "really", "actually", "basically", "because", "maybe", "still",
        "even", "ever", "never", "always", "know", "think", "thought", "mean", "guess", "feel", "see", "seeing", "saw", "come", "came", "going", "gone",
        "doing", "done", "did", "does", "being", "much", "more", "most", "many", "little", "bit", "lot", "way", "kind", "back", "down", "over", "first",
        "last", "next", "other", "another", "same", "before", "after", "while", "instead", "yourself", "myself", "everything", "anything", "nothing",
        "than", "why", "wow", "god",
    ])

    public static func likeness(_ request: String, _ other: String) -> Int {
        func keywords(_ text: String) -> Set<String> {
            let all = Set(Words.normalized(text).filter { $0.count >= 3 && !small.contains($0) }), telling = all.subtracting(everyday)
            return telling.isEmpty ? all : telling
        }
        return keywords(request).intersection(keywords(other)).reduce(0) { $0 + (verbs.contains($1) || asking.contains($1) ? 1 : 2) }
    }

    public static func addition(_ request: String) -> String? {
        let words = Words.tokens(request)
        for opening in [["and", "also"], ["oh", "and"], ["and", "then"], ["after", "that"], ["also"], ["then"]]
        where words.count > opening.count && words.prefix(opening.count).map(\.word) == opening { return String(request[words[opening.count].range.lowerBound...]) }
        return nil
    }
}
