/// A request clear enough to act on without an AI. What is on screen decides later which control "click Send" means.
public enum InstantCommand: Equatable, Sendable {
    public enum Amount: Sendable { case little, normal, lot, end }
    public enum Target: Equatable, Sendable {
        case number(Int)
        case label(String)
        /// Wherever the pointer is.
        case pointer
    }

    case scroll(Action.Direction, Amount)
    case click(Target, Action.Click)
    /// The user's exact words.
    case type(String)
    case key(KeyCombo, times: Int)
    case find(String)
    /// An app, folder or site.
    case open(String)
    case switchTo(app: String)
    /// Without an app, the window in front.
    case arrange(app: String?, Action.Placement)
    case showNumbers, hideNumbers
    case again
    /// "A little more", after something that has an amount.
    case more(Amount)

    /// True when more words are likely to follow, so a short pause isn't the end.
    public var isOpenEnded: Bool {
        switch self {
        case .type, .find: true
        default: false
        }
    }

    /// What is on screen has to be read first.
    public var needsControls: Bool {
        switch self {
        case .click(.number, _), .click(.label, _), .showNumbers: true
        default: false
        }
    }

    public var isByNumber: Bool { if case .click(.number, _) = self { true } else { false } }
}

extension InstantCommand {
    /// Reads a whole sentence. Anything that isn't clearly one of these is nil, and goes to the AI.
    public static func parse(_ text: String) -> InstantCommand? { parseExactly(text) ?? parseLoosely(text) }

    private static let fillers: Set<String> = ["uh", "um", "so", "and", "okay", "ok", "well", "oh", "alright", "i"]
    /// The words of commands that leave no room for a name or free text.
    private static let closedWords = Set(fixed.keys.flatMap { $0.split(separator: " ").map(String.init) })
        .union(["scroll", "page", "down", "press", "click", "double", "right", "left", "arrow", "bottom", "window", "enter", "escape", "times", "twice", "number"])
        .union(Words.numberWords)

    /// Short sentences that are almost a command: "um, scroll down" or "page downs". Only for commands without a name
    /// or free text in them, where a near miss can't mean something else.
    private static func parseLoosely(_ text: String) -> InstantCommand? {
        var words = Words.normalized(text)
        if let first = words.first, fillers.contains(first) { words.removeFirst() }
        guard (1...7).contains(words.count) else { return nil }
        words = words.map { word in
            guard word.count >= 4, !closedWords.contains(word) else { return word }
            let near = closedWords.filter { $0.count >= 4 && abs($0.count - word.count) <= 1 && Words.errors(expected: $0.map(String.init), heard: word.map(String.init)) == 1 }
            return near.count == 1 ? near.first! : word
        }
        switch parseExactly(words.joined(separator: " ")) {
        case let command? where command.isClosed: return command
        default: return nil
        }
    }

    private var isClosed: Bool {
        switch self {
        case .type, .find, .open, .switchTo, .click(.label, _), .arrange(.some, _): false
        default: true
        }
    }

    private static func parseExactly(_ text: String) -> InstantCommand? {
        var tokens = Words.tokens(text)[...]
        for opening in [["please"], ["can", "you"], ["could", "you"], ["would", "you"], ["please"], ["now"], ["just"]]
        where tokens.map(\.word).starts(with: opening) { tokens = tokens.dropFirst(opening.count) }
        for ending in [["for", "me"], ["please"], ["now"], ["for", "me"]]
        where tokens.count > ending.count && Array(tokens.suffix(ending.count).map(\.word)) == ending { tokens = tokens.dropLast(ending.count) }
        guard let first = tokens.first else { return nil }

        // Dictation keeps the user's words as they are, whatever they say.
        if first.word == "type" {
            guard tokens.count > 1 else { return nil }
            return .type(exactWords(text[tokens[tokens.startIndex + 1].range.lowerBound...]))
        }

        let words = tokens.map(\.word)
        guard !holdsTwoRequests(words) else { return nil }
        let phrase = Phrase(words: words, text: text, tokens: Array(tokens))
        return fixed[words.joined(separator: " ")]
            ?? scroll(phrase) ?? window(phrase) ?? key(phrase) ?? click(phrase) ?? find(phrase) ?? open(phrase)
    }

    /// A sentence being taken apart from the front.
    private struct Phrase {
        var words: [String]
        let text: String
        var tokens: [(word: String, range: Range<String.Index>)]

        /// Removes the first of `openings` that fits.
        mutating func take(_ openings: [String]) -> String? {
            for opening in openings {
                let parts = opening.split(separator: " ").map(String.init)
                if words.starts(with: parts) {
                    words.removeFirst(parts.count)
                    tokens.removeFirst(parts.count)
                    return opening
                }
            }
            return nil
        }

        mutating func takeLast(_ endings: [String]) -> String? {
            for ending in endings {
                let parts = ending.split(separator: " ").map(String.init)
                if words.count > parts.count, words.suffix(parts.count) == parts[...] {
                    words.removeLast(parts.count)
                    tokens.removeLast(parts.count)
                    return ending
                }
            }
            return nil
        }

        /// What is left, as it was written.
        var rest: String {
            guard let first = tokens.first, let last = tokens.last else { return "" }
            return String(text[first.range.lowerBound..<last.range.upperBound])
        }
    }

    /// The transcriber ends every sentence with a full stop. In a single sentence the user didn't dictate it.
    private static func exactWords(_ text: Substring) -> String {
        var exact = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let inner = exact.dropLast()
        if exact.hasSuffix("."), !inner.hasSuffix("."), !inner.contains(where: { ".!?".contains($0) }) { exact.removeLast() }
        return exact
    }

    private static let verbs: Set<String> = [
        "open", "click", "press", "type", "write", "search", "find", "scroll", "go", "close", "play", "send", "tell", "ask",
        "read", "copy", "paste", "put", "move", "select", "show", "start", "look", "make", "create", "check", "reply", "switch",
    ]

    /// "Open Safari and search for flights" needs the AI. "Click Terms and conditions" doesn't.
    private static func holdsTwoRequests(_ words: [String]) -> Bool {
        words.contains("then") || zip(words, words.dropFirst()).contains { $0 == "and" && verbs.contains($1) }
    }

    // MARK: - Scrolling

    private static let directions: [String: (Action.Direction, Amount)] = [
        "up": (.up, .normal), "down": (.down, .normal), "left": (.left, .normal), "right": (.right, .normal),
        "to the left": (.left, .normal), "to the right": (.right, .normal),
        "to the top": (.up, .end), "to the bottom": (.down, .end), "to top": (.up, .end), "to bottom": (.down, .end),
        "all the way up": (.up, .end), "all the way down": (.down, .end),
        "to the top of the page": (.up, .end), "to the bottom of the page": (.down, .end), "": (.down, .normal),
    ]
    private static let amounts: [String: Amount] = [
        "a bit": .little, "a little": .little, "a little bit": .little, "a tiny bit": .little, "slightly": .little, "just a bit": .little,
        "a lot": .lot, "a lot more": .lot, "way": .lot, "all the way": .end, "more": .normal, "a bit more": .little, "a little more": .little,
        "some more": .normal, "further": .normal,
    ]
    private static let amountPhrases = amounts.keys.sorted { $0.count > $1.count }

    private static func scroll(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        guard let verb = phrase.take(["scroll", "page", "go"]) else { return nil }
        var amount: Amount?
        if directions[phrase.words.joined(separator: " ")] == nil {
            amount = (phrase.take(amountPhrases) ?? phrase.takeLast(amountPhrases)).flatMap { amounts[$0] }
            _ = phrase.take(["back"])
        }
        guard let (direction, usual) = directions[phrase.words.joined(separator: " ")] else { return nil }
        switch verb {
        // "Go up" could mean a folder or a floor. "Go to the top" can't.
        case "go" where usual != .end: return nil
        case "page": return phrase.words == ["up"] || phrase.words == ["down"] ? .scroll(direction, .lot) : nil
        default: return .scroll(direction, usual == .end ? .end : amount ?? usual)
        }
    }

    // MARK: - Windows

    private static let places: [(String, Action.Placement)] = [
        ("to the left half", .left), ("to the right half", .right), ("to the left side", .left), ("to the right side", .right),
        ("on the left side", .left), ("on the right side", .right), ("to the left", .left), ("to the right", .right),
        ("on the left", .left), ("on the right", .right), ("full screen", .full), ("fullscreen", .full), ("left", .left), ("right", .right),
    ]

    private static func window(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        func app(_ phrase: Phrase) -> String?? {
            var phrase = phrase
            if phrase.words.isEmpty || ["it", "this", "window", "the window", "this window", "that window", "my window"].contains(phrase.words.joined(separator: " ")) {
                return .some(nil)
            }
            _ = phrase.takeLast(["window"])
            _ = phrase.take(["the", "my"])
            return phrase.words.count <= 3 ? phrase.rest : nil
        }
        if let verb = phrase.take(["maximize", "maximise", "minimize", "minimise"]) {
            return app(phrase).map { .arrange(app: $0, verb.hasPrefix("max") ? .full : .minimize) }
        }
        let verb = phrase.take(["move", "put", "but", "snap", "make", "window"])
        guard let ending = phrase.takeLast(places.map(\.0)) ?? (phrase.words.isEmpty ? nil : places.first { $0.0 == phrase.words.joined(separator: " ") }?.0),
            let place = places.first(where: { $0.0 == ending })?.1
        else { return nil }
        if phrase.words.joined(separator: " ") == ending { phrase.words = []; phrase.tokens = [] }
        switch verb {
        // "But notes on the left" is how "put Notes on the left" sometimes sounds.
        case nil: return place == .full && phrase.words.isEmpty ? .arrange(app: nil, .full) : nil
        case "make" where place != .full: return nil
        case "window": return phrase.words.isEmpty ? .arrange(app: nil, place) : nil
        default: return app(phrase).map { .arrange(app: $0, place) }
        }
    }

    // MARK: - Keys

    private static let modifiers: [String: KeyCombo.Modifier] = [
        "command": .cmd, "cmd": .cmd, "control": .ctrl, "ctrl": .ctrl, "option": .opt, "alt": .opt, "shift": .shift,
    ]
    private static let keys: [String: String] = {
        var keys = [
            "enter": "return", "return": "return", "escape": "esc", "esc": "esc", "tab": "tab", "tap": "tab", "space": "space", "space bar": "space",
            "spacebar": "space", "backspace": "delete", "delete": "delete", "forward delete": "forwarddelete",
            "page up": "pageup", "page down": "pagedown", "home": "home", "end": "end", "plus": "+", "minus": "-", "comma": ",",
            "period": ".", "slash": "/",
        ]
        for arrow in ["up", "down", "left", "right"] {
            for name in [arrow, "\(arrow) arrow", "arrow \(arrow)"] { keys[name] = arrow }
        }
        for number in 1...12 { keys["f\(number)"] = "f\(number)"; keys["f \(number)"] = "f\(number)" }
        return keys
    }()

    private static func key(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        guard phrase.take(["press", "hit", "push"]) != nil else { return nil }
        _ = phrase.take(["the", "thee"])
        var times = 1
        if phrase.takeLast(["twice", "two times"]) != nil { times = 2 } else if phrase.takeLast(["times"]) != nil {
            guard let count = Words.number(phrase.words.suffix(1)), (1...20).contains(count) else { return nil }
            times = count
            phrase.words.removeLast()
        }
        let saysKey = phrase.takeLast(["key"]) != nil
        var held: Set<KeyCombo.Modifier> = []
        while phrase.words.count > 1, let modifier = modifiers[phrase.words[0]] { held.insert(modifier); phrase.words.removeFirst() }
        let name = phrase.words.joined(separator: " ")
        if let key = keys[name] { return .key(KeyCombo(held, key), times: times) }
        if let digit = Words.number(phrase.words), (0...9).contains(digit), !held.isEmpty || saysKey { return .key(KeyCombo(held, "\(digit)"), times: times) }
        guard name.count == 1, name.first!.isLetter else { return nil }
        return .key(KeyCombo(held, name), times: times)
    }

    // MARK: - Clicking

    /// Words that point at something only the AI can work out from the screen.
    private static let vague: Set<String> = [
        "first", "second", "third", "fourth", "fifth", "last", "next", "previous", "that", "this", "it", "one", "other", "top", "bottom",
        "a", "an", "any", "some", "something", "every", "all", "which", "where", "for", "with",
    ]

    private static func click(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        let verbs: [(String, Action.Click)] = [
            ("double click", .double), ("right click", .right), ("left click", .left), ("click", .left), ("tap", .left), ("press", .left),
            ("choose", .left), ("select", .left), ("number", .left),
        ]
        guard let verb = phrase.take(verbs.map(\.0)), let kind = verbs.first(where: { $0.0 == verb })?.1 else { return nil }
        _ = phrase.take(["on"])
        if phrase.words.isEmpty || phrase.words == ["here"] {
            return ["double click", "right click", "left click", "click"].contains(verb) ? .click(.pointer, kind) : nil
        }
        let saysNumber = phrase.take(["number", "the number"]) != nil || verb == "number"
        if let number = Words.number(phrase.words) { return .click(.number(number), kind) }
        guard !saysNumber else { return nil }
        _ = phrase.take(["the", "my"])
        _ = phrase.takeLast(["button", "link", "tab", "icon", "checkbox", "check box", "menu", "field"])
        guard (1...5).contains(phrase.words.count), vague.isDisjoint(with: phrase.words) else { return nil }
        return .click(.label(phrase.rest), kind)
    }

    // MARK: - Finding and opening

    private static func find(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        let here = ["on this page", "on the page", "in this page", "on here", "in this document", "in the document"]
        if phrase.take(["search this page for", "search the page for", "find the word", "find the words"]) != nil {
            _ = phrase.takeLast(here)
        } else {
            // "Find a good restaurant" is a job for the AI, so this needs to say where.
            guard phrase.take(["find", "search for", "look for"]) != nil, phrase.takeLast(here) != nil else { return nil }
        }
        return phrase.words.isEmpty ? nil : .find(phrase.rest)
    }

    private static func open(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        // "Open wikipedia.org", heard as one word.
        if phrase.words.first?.hasPrefix("open") == true, phrase.words.count > 1, let site = site(String(phrase.rest.dropFirst(4))), site.contains(".") { return .open(site) }
        guard let verb = phrase.take(["open up", "open", "launch", "go to", "visit", "switch to", "switch two", "switch over to", "focus on", "focus"]) else { return nil }
        if let site = site(phrase.rest) { return verb.hasPrefix("switch") || verb.hasPrefix("focus") ? nil : .open(site) }
        _ = phrase.take(["the", "my"])
        _ = phrase.takeLast(["app", "application", "folder", "window"])
        guard (1...4).contains(phrase.words.count), vague.isDisjoint(with: phrase.words),
            Set(["tab", "page", "file", "new", "about", "in", "from", "latest"]).isDisjoint(with: phrase.words)
        else { return nil }
        switch verb {
        case "open", "open up", "launch": return .open(phrase.rest)
        case "go to", "visit": return nil
        default: return .switchTo(app: phrase.rest)
        }
    }

    /// "GitHub dot com" and "github.com" as an address. Nil for anything else.
    private static func site(_ text: String) -> String? {
        let address = text.lowercased().replacing(" dot ", with: ".").replacing(" slash ", with: "/")
        return address.wholeMatch(of: /(https?:\/\/)?([a-z0-9-]+\.)+[a-z]{2,}(\/\S*)?/) != nil ? address : nil
    }

    // MARK: - Fixed phrases

    private static let fixed: [String: InstantCommand] = {
        func key(_ combo: String) -> InstantCommand { .key(KeyCombo(combo)!, times: 1) }
        let groups: [(InstantCommand, [String])] = [
            (key("cmd+c"), ["copy", "copy that", "copy this", "copy it"]),
            (key("cmd+v"), ["paste", "paste that", "paste it", "paste here", "paste it here"]),
            (key("cmd+x"), ["cut", "cut that", "cut this", "cut it"]),
            (key("cmd+z"), ["undo", "undo that", "undo it", "undo this"]),
            (key("cmd+shift+z"), ["redo", "redo that", "redo it"]),
            (key("cmd+a"), ["select all", "select everything", "select all of it"]),
            (key("cmd+s"), ["save", "save it", "save this", "save that", "save the file", "save the document"]),
            (key("cmd+f"), ["find", "find on page", "search this page", "search the page"]),
            (key("cmd+t"), ["new tab", "open a new tab", "open new tab", "open another tab"]),
            (key("cmd+w"), ["close tab", "close the tab", "close this tab"]),
            (key("cmd+shift+t"), ["reopen tab", "reopen the tab", "reopen closed tab", "reopen close tab", "reopen the closed tab", "reopen the last tab", "reopen that tab"]),
            (key("ctrl+tab"), ["next tab", "go to the next tab", "switch to the next tab"]),
            (key("ctrl+shift+tab"), ["previous tab", "go to the previous tab", "switch to the previous tab"]),
            (key("cmd+["), ["back", "go back", "go back a page"]),
            (key("cmd+]"), ["forward", "go forward", "go forward a page"]),
            (key("cmd+r"), ["reload", "refresh", "reload the page", "refresh the page", "reload this page", "refresh this page"]),
            (key("cmd++"), ["zoom in"]),
            (key("cmd+-"), ["zoom out"]),
            (key("cmd+0"), ["reset zoom", "reset the zoom", "actual size"]),
            (key("cmd+n"), ["new window", "open a new window", "open new window"]),
            (.showNumbers, ["show numbers", "show the numbers", "show me the numbers", "show me numbers"]),
            (.hideNumbers, ["hide numbers", "hide the numbers"]),
            (.again, ["again", "do it again", "do that again", "one more time", "once more", "repeat that"]),
            (.more(.normal), ["more", "some more"]),
            (.more(.little), ["a little more", "a bit more", "a little bit more", "just a bit more", "just a little more"]),
            (.more(.lot), ["a lot more", "much more"]),
        ]
        return Dictionary(uniqueKeysWithValues: groups.flatMap { command, phrases in phrases.map { ($0, command) } })
    }()
}
