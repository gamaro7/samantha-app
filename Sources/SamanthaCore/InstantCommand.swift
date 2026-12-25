public enum InstantCommand: Equatable, Sendable {
    public enum Amount: Sendable { case little, normal, lot, end }
    public enum Target: Equatable, Sendable {
        case number(Int)
        case label(String)
        case pointer
    }

    case scroll(Action.Direction, Amount)
    case glide(Glide)
    case steer(Steering)
    case click(Target, Action.Click)
    case type(String)
    case key(KeyCombo, times: Int)
    case find(String)
    case open(String)
    case settings(SettingsPane?)
    case switchTo(app: String)
    case arrange(app: String?, Action.Placement)
    case fullScreen(isFilm: Bool)
    case showNumbers, hideNumbers
    case again
    case more(Amount)
    case cover, lock, leaving

    public var isOpenEnded: Bool {
        switch self {
        case .type, .find: true
        default: false
        }
    }

    private var isNamed: Bool {
        switch self {
        case .open, .switchTo, .arrange(.some, _), .click(.label, _): true
        default: false
        }
    }

    public var isArranging: Bool {
        switch self {
        case .arrange, .fullScreen: true
        default: false
        }
    }

    public var mayMeanMore: Bool { if case .fullScreen = self { true } else { isNamed } }

    public var needsControls: Bool {
        switch self {
        case .click(.number, _), .click(.label, _), .showNumbers: true
        default: false
        }
    }

    public var protects: Bool { [.cover, .lock, .leaving].contains(self) }

    public var origin: ActionContext.Origin { self == .leaving ? .ai : .user }

    public var isWhole: Bool { if case .steer(let steering) = self { !steering.isOnlyAWay } else { !isOpenEnded && !protects } }

    public var glide: Glide? { if case .glide(let glide) = self { glide } else { nil } }

    public var isByNumber: Bool { if case .click(.number, _) = self { true } else { false } }
}

extension InstantCommand {
    public static func parse(_ text: String) -> InstantCommand? { parseExactly(text) ?? parseLoosely(text) }

    private static let fillers: Set<String> = ["uh", "um", "so", "and", "okay", "ok", "well", "oh", "alright", "i"]
    private static let closedWords = Set(fixed.keys.flatMap { $0.split(separator: " ").map(String.init) })
        .union(zoomResets.flatMap { $0.split(separator: " ").map(String.init) })
        .union(["scroll", "page", "down", "press", "click", "double", "right", "left", "arrow", "bottom", "window", "enter", "escape", "times", "twice", "number"])
        .union(Words.numberWords).union(Steering.words)

    private static func parseLoosely(_ text: String) -> InstantCommand? {
        var words = Words.normalized(text)
        if let first = words.first, fillers.contains(first) { words.removeFirst() }
        guard (1...7).contains(words.count) else { return nil }
        let near = words.map { word in
            guard word.count >= 4, !closedWords.contains(word) else { return word }
            let known = closedWords.filter { $0.count >= 4 && abs($0.count - word.count) <= 1 && Words.errors(expected: $0.map(String.init), heard: word.map(String.init)) == 1 }
            return known.count == 1 ? known.first! : word
        }
        for said in [words, near] {
            if let command = parseExactly(said.joined(separator: " ")), command.isClosed, said == words || !command.protects { return command }
        }
        return nil
    }

    private var isClosed: Bool { !isOpenEnded && !isNamed }

    private static func parseExactly(_ text: String) -> InstantCommand? {
        let all = Words.tokens(text), asked = Words.withoutPoliteness(all.map(\.word)[...])
        let tokens = all[asked.indices]
        guard let first = tokens.first else { return nil }

        if first.word == "type" {
            guard tokens.count > 1 else { return nil }
            return .type(exactWords(text[tokens[tokens.startIndex + 1].range.lowerBound...]))
        }

        let words = tokens.map(\.word)
        guard !holdsTwoRequests(words) else { return nil }
        if farewells.contains(words.joined(separator: " ")) { return .leaving }
        let phrase = Phrase(words: words, text: text, tokens: Array(tokens))
        let whole = String(text[first.range.lowerBound...]).replacing("%", with: " percent")
        return fixed[words.joined(separator: " ")] ?? scroll(phrase) ?? Steering.parse(Words.normalized(whole)).map(InstantCommand.steer)
            ?? zoom(phrase) ?? window(phrase) ?? key(phrase) ?? click(phrase) ?? find(phrase) ?? open(phrase)
    }

    private struct Phrase {
        var words: [String]
        let text: String
        var tokens: [(word: String, range: Range<String.Index>)]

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

        mutating func takeTimes() -> Int? {
            if takeLast(["twice", "two times"]) != nil { return 2 }
            guard takeLast(["times"]) != nil else { return 1 }
            guard let count = Words.number(words.suffix(1)), (1...20).contains(count) else { return nil }
            words.removeLast()
            tokens.removeLast()
            return count
        }

        var rest: String {
            guard let first = tokens.first, let last = tokens.last else { return "" }
            return String(text[first.range.lowerBound..<last.range.upperBound])
        }
    }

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

    private static func holdsTwoRequests(_ words: [String]) -> Bool {
        words.contains("then") || zip(words, words.dropFirst()).contains { $0 == "and" && verbs.contains($1) }
    }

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
            if phrase.words.count > 1 { _ = phrase.take(["back"]) }
        }
        guard let (direction, usual) = directions[phrase.words.joined(separator: " ")] else { return nil }
        switch verb {
        case "go" where usual != .end: return nil
        case "page": return phrase.words == ["up"] || phrase.words == ["down"] ? .scroll(direction, .lot) : nil
        default: return .scroll(direction, usual == .end ? .end : amount ?? usual)
        }
    }

    private static let pages = ["the", "this", "that"].flatMap { which in ["page", "web page", "webpage", "website", "site"].map { "\(which) \($0)" } }
    private static let zoomPlaces = ["on", "in", "of"].flatMap { side in pages.map { "\(side) \($0)" } } + ["here"]
    private static let zoomWays = ["zoom": ["in": "+", "out": "-"], "make": ["bigger": "+", "larger": "+", "smaller": "-"]]
    private static let zoomResets: Set<String> = [
        "reset zoom", "reset the zoom", "reset zoom level", "reset the zoom level", "reset the page zoom", "zoom reset", "undo zoom", "undo the zoom", "actual size", "back to actual size",
        "back to normal size", "normal zoom", "back to normal zoom", "default zoom", "zoom to normal", "zoom back to normal",
    ]

    private static func zoom(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        guard let times = phrase.takeTimes() else { return nil }
        var amount = phrase.takeLast(amountPhrases)
        _ = phrase.takeLast(zoomPlaces)
        if zoomResets.contains(phrase.words.joined(separator: " ")) { return .key(KeyCombo([.cmd], "0"), times: 1) }
        if phrase.take(["zoom to", "zoom back to", "set zoom to", "set the zoom to", "set the zoom level to"]) != nil {
            _ = phrase.takeLast(["percent"])
            return Words.number(phrase.words) == 100 ? .key(KeyCombo([.cmd], "0"), times: 1) : nil
        }
        guard let verb = phrase.take(["zoom", "make"]), phrase.take(pages) != nil || verb == "zoom" else { return nil }
        if verb == "make", ["normal size", "actual size"].contains(phrase.words.joined(separator: " ")) { return .key(KeyCombo([.cmd], "0"), times: 1) }
        amount = amount ?? phrase.take(amountPhrases) ?? phrase.takeLast(amountPhrases + ["again"])
        guard let way = zoomWays[verb]?[phrase.words.joined(separator: " ")] else { return nil }
        let steps = switch amount.flatMap({ amounts[$0] }) { case .lot: 3; case .end: 10; default: 1 }
        return .key(KeyCombo([.cmd], way), times: max(times, steps))
    }

    private static let places: [(String, Action.Placement)] = [
        ("to the left half", .left), ("to the right half", .right), ("to the left side", .left), ("to the right side", .right),
        ("on the left side", .left), ("on the right side", .right), ("to the left", .left), ("to the right", .right),
        ("on the left", .left), ("on the right", .right), ("in full screen", .full), ("in fullscreen", .full), ("full screen", .full), ("fullscreen", .full), ("left", .left), ("right", .right),
    ]

    private static let films = Set(["video", "film", "movie"].flatMap { film in [[film]] + ["the", "this", "that", "my"].map { [$0, film] } })

    private static func window(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        func app(_ phrase: Phrase) -> String?? {
            var phrase = phrase
            if phrase.words.isEmpty || ["it", "this", "window", "the window", "this window", "that window", "my window"].contains(phrase.words.joined(separator: " ")) {
                return .some(nil)
            }
            _ = phrase.takeLast(["window"])
            _ = phrase.take(["the", "my"])
            guard phrase.words.count <= 3 else { return nil }
            return phrase.rest
        }
        if let verb = phrase.take(["maximize", "maximise", "minimize", "minimise"]) {
            return app(phrase).map { .arrange(app: $0, verb.hasPrefix("max") ? .full : .minimize) }
        }
        let verb = phrase.take(["move", "put", "but", "snap", "make", "window"])
        guard let ending = phrase.takeLast(places.map(\.0)) ?? (phrase.words.isEmpty ? nil : places.first { $0.0 == phrase.words.joined(separator: " ") }?.0),
            let place = places.first(where: { $0.0 == ending })?.1
        else { return nil }
        if phrase.words.joined(separator: " ") == ending { phrase.words = []; phrase.tokens = [] }
        if place == .full, films.contains(phrase.words) { return .fullScreen(isFilm: true) }
        func arranged(_ app: String?) -> InstantCommand { app == nil && place == .full ? .fullScreen(isFilm: false) : .arrange(app: app, place) }
        switch verb {
        case nil: return place == .full && phrase.words.isEmpty ? arranged(nil) : nil
        case "make" where place != .full: return nil
        case "window": return phrase.words.isEmpty ? arranged(nil) : nil
        default: return app(phrase).map(arranged)
        }
    }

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
        guard let times = phrase.takeTimes() else { return nil }
        let saysKey = phrase.takeLast(["key"]) != nil
        var held: Set<KeyCombo.Modifier> = []
        while phrase.words.count > 1, let modifier = KeyCombo.Modifier.named[phrase.words[0]] { held.insert(modifier); phrase.words.removeFirst() }
        let name = phrase.words.joined(separator: " ")
        if let key = keys[name] { return .key(KeyCombo(held, key), times: times) }
        if let digit = Words.number(phrase.words), (0...9).contains(digit), !held.isEmpty || saysKey { return .key(KeyCombo(held, "\(digit)"), times: times) }
        guard name.count == 1, name.first!.isLetter else { return nil }
        return .key(KeyCombo(held, name), times: times)
    }

    private static let vague: Set<String> = [
        "first", "second", "third", "fourth", "fifth", "last", "next", "previous", "that", "this", "it", "one", "other", "top", "bottom",
        "a", "an", "any", "some", "something", "every", "all", "which", "where", "for", "with",
    ]

    private static let atTheMouse: Set<String> = ["here", "right here", "this", "this here", "this one"]

    private static func click(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        let verbs: [(String, Action.Click)] = [
            ("double click", .double), ("right click", .right), ("left click", .left), ("click", .left), ("tap", .left), ("press", .left),
            ("choose", .left), ("select", .left), ("number", .left),
        ]
        guard let verb = phrase.take(verbs.map(\.0)), let kind = verbs.first(where: { $0.0 == verb })?.1 else { return nil }
        _ = phrase.take(["on"])
        if phrase.words.isEmpty || atTheMouse.contains(phrase.words.joined(separator: " ")) {
            return ["double click", "right click", "left click", "click"].contains(verb) ? .click(.pointer, kind) : nil
        }
        let saysNumber = phrase.take(["number", "the number"]) != nil || verb == "number"
        if let number = Words.number(phrase.words) { return .click(.number(number), kind) }
        guard !saysNumber else { return nil }
        _ = phrase.take(["the", "my"])
        _ = phrase.takeLast(["button", "link", "tab", "icon", "checkbox", "check box", "menu", "field"])
        guard (1...5).contains(phrase.words.count), let first = phrase.words.first, !vague.contains(first) else { return nil }
        return .click(.label(phrase.rest), kind)
    }

    private static func find(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        let here = ["on this page", "on the page", "in this page", "on here", "in this document", "in the document"]
        if phrase.take(["search this page for", "search the page for", "find the word", "find the words"]) != nil {
            _ = phrase.takeLast(here)
        } else {
            guard phrase.take(["find", "search for", "look for"]) != nil, phrase.takeLast(here) != nil else { return nil }
        }
        return phrase.words.isEmpty ? nil : .find(phrase.rest)
    }

    private static func open(_ start: Phrase) -> InstantCommand? {
        var phrase = start
        if phrase.words.first?.hasPrefix("open") == true, phrase.words.count > 1, let site = site(String(phrase.rest.dropFirst(4))), site.contains(".") { return .open(site) }
        guard let verb = phrase.take(["open up", "open", "launch", "go to", "visit", "switch to", "switch two", "switch over to", "focus on", "focus"]) else { return nil }
        if verb.hasPrefix("open"), let own = ownSettings(phrase.rest) { return own }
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

    private static func ownSettings(_ text: String) -> InstantCommand? {
        var words = Words.normalized(text)
        guard words.count >= 2, ["settings", "setting"].contains(words.removeLast()), ["your", "samantha", "samanthas", "samantha's"].contains(words.removeFirst()) else { return nil }
        return words.isEmpty ? .settings(nil) : SettingsPane(named: words.joined(separator: " ")).map(InstantCommand.settings)
    }

    private static func site(_ text: String) -> String? {
        let address = text.lowercased().replacing(" dot ", with: ".").replacing(" slash ", with: "/")
        return address.wholeMatch(of: /(https?:\/\/)?([a-z0-9-]+\.)+[a-z]{2,}(\/\S*)?/) != nil ? address : nil
    }

    private static let farewells: Set<String> = {
        func all(_ starts: [String], _ ends: [String]) -> [String] { starts.flatMap { start in ends.map { "\(start) \($0)" } } }
        let away = ["leaving", "heading out", "going out", "stepping out", "stepping away"]
        return Set(away + all(["i'm", "i am"], away + ["off"]) + all(["i need to", "i have to", "i've got to", "i gotta", "gotta"], ["leave", "go", "head out", "run"]))
    }()

    private static let fixed: [String: InstantCommand] = {
        func key(_ combo: String) -> InstantCommand { .key(KeyCombo(combo)!, times: 1) }
        let thisMac = ["the", "my", "this"].flatMap { which in Words.thisMac.map { "\(which) \($0)" } }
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
            (key("cmd+n"), ["new window", "open a new window", "open new window"]),
            (.arrange(app: nil, .windowed), ["leave", "exit", "get out of", "close", "stop", "end"].flatMap { ["\($0) full screen", "\($0) fullscreen", "\($0) the full screen"] }),
            (.showNumbers, ["show numbers", "show the numbers", "show me the numbers", "show me numbers"]),
            (.hideNumbers, ["hide numbers", "hide the numbers"]),
            (.cover, ["activate cover", "activate the cover", "turn on the cover", "turn the cover on"] + thisMac.flatMap { ["cover \($0)", "hide \($0)"] }),
            (.lock, ["activate lock", "activate the lock", "lock screen"] + thisMac.map { "lock \($0)" }),
            (.again, ["again", "do it again", "do that again", "one more time", "once more", "repeat that"]),
            (.more(.normal), ["more", "some more"]),
            (.more(.little), ["a little more", "a bit more", "a little bit more", "just a bit more", "just a little more"]),
            (.more(.lot), ["a lot more", "much more"]),
        ]
        return Dictionary(uniqueKeysWithValues: groups.flatMap { command, phrases in phrases.map { ($0, command) } })
    }()
}
