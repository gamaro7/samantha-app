import Foundation

public enum ActionOutcome: Sendable {
    case done
    case landed(String)
    case text(String)
    case problem(String, hint: String = "")
    case lost(String)
    case doneBefore(String)
    case question(Question, go: @Sendable () async -> ActionOutcome)
}

extension ActionOutcome {
    public static let messageWent = "The message box is empty now, so the message went."
    public var isDone: Bool { switch self { case .done, .landed: true; default: false } }
}

public struct Question: Hashable, Sendable {
    public let text: String
    public let detail: String?
    public let yes: String, no: String
    public let needsHand: Bool
    public let isMessage: Bool
    let window: String
    private(set) var step = ""
    private(set) var kind = "do this step"
    private(set) var target = StepTarget()
    private(set) var isCommand = false
    public private(set) var isNameless = false, carriesText = false
    public private(set) var isOffer = false

    public var needsFaceID: Bool { needsHand || isCommand }

    public init(_ text: String, detail: String? = nil, yes: String, no: String, needsHand: Bool = false, isMessage: Bool = false, window: String = "") {
        (self.text, self.detail, self.yes, self.no, self.needsHand, self.isMessage, self.window) = (text, detail, yes, no, needsHand, isMessage, window)
    }

    private static let longestRead = 240
    private var readable: String? { detail?.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    public var isReadWhole: Bool { (readable?.count ?? 0) <= Self.longestRead }

    public var spoken: String {
        let asked = readable.map { "\(text) It says: \($0.cut(to: Self.longestRead))" } ?? text
        return needsHand ? "\(asked) Click \(yes) if you’re sure." : asked
    }

    public init(about action: Action, _ risk: Risk, _ c: ActionContext) {
        self.init(asked: action, risk, c)
        (isCommand, isOffer, carriesText) = (risk == .command, risk == .cover, risk == .leak)
        (kind, target) = (Self.kind(of: action, risk, c), StepTarget(of: action, risk, c))
        if case .click = action { isNameless = !isAbout(c) }
    }

    private func isAbout(_ c: ActionContext) -> Bool {
        let isNamed = c.target.map { !$0.label.isEmpty && !$0.isOnlyABox } ?? false
        return isNamed || detail != nil || c.opening != nil || c.selection?.name.isEmpty == false || isMessage && (c.sentBefore || !c.recipients.isEmpty)
    }

    private init(asked action: Action, _ risk: Risk, _ c: ActionContext) {
        if case .key(let combo) = action, !c.edits(with: combo), case .item(let path) = c.keyMenu {
            self.init(asked: .menu(path), risk, c)
            step = String(action.line.prefix { $0 != " " })
            return
        }
        let place = c.site.flatMap { $0.isEmpty ? nil : "on \($0)" } ?? "in \(c.app)"
        let named = c.named(by: action)
        let label = Self.short(named?.label ?? "")
        let menu: String? = if case .menu(let path) = action { path.last.map(Self.short) } else { nil }
        let thing = menu ?? (label.isEmpty ? nil : label)
        let press = thing.map { "Press “\($0)” \(place)?" }
        let isPress = switch action { case .press, .click, .menu: true; default: false }
        let chosen = c.selection.flatMap { $0.name.isEmpty ? nil : "“\(Self.short($0.name))”" + ($0.count > 1 ? " and \($0.count - 1) more" : "") }
        let hand = risk.needsHand
        let draft = c.focus.flatMap { $0.isText && !$0.isSecure ? $0.value : nil }.flatMap { $0.isEmpty ? nil : $0 }
        if risk == .send {
            let typed: String? = switch action { case .write(_, let text, _), .type(_, let text): text; default: nil }
            let sending = "Send this\(Self.to(c.recipients)) \(place)?"
            let named = isPress ? Risk.phrases(of: .send, in: Risk.split(thing ?? "")).first?.joined(separator: " ") : nil
            let verb = named.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Send"
            let text = c.sentBefore ? "\(verb) it again?" : isPress && c.recipients.isEmpty ? press ?? sending : sending
            self.init(text, detail: typed ?? draft, yes: c.sentBefore ? verb : "Send", no: c.sentBefore ? "Don’t \(verb.lowercased())" : "Don’t send",
                      needsHand: Risk.mentionsMoney(c.said), isMessage: true, window: c.thread)
            return
        }
        switch (risk, action) {
        case (.cover, _): self.init("Cover the screen?", yes: "Cover it", no: "Not now")
        case (.lock, _): self.init("Lock this Mac?", yes: "Lock it", no: "Not now")
        case (.leak, _):
            let address = if case .website(let url)? = c.opening { url.absoluteString } else { draft ?? "" }
            self.init("Open “\(Self.short(address))”? It may carry text from your screen.", yes: "Open", no: "Don’t open")
        case (.erase, .key(let combo)) where ["return", "enter"].contains(combo.key):
            let button = Self.short(c.defaultButton?.label ?? "")
            self.init("Press Return \(place)? It may \(button.isEmpty ? "delete something" : "press “\(button)”").", yes: "Press it", no: "Don’t", needsHand: hand)
        case (.erase, .key):
            let isThing = !label.isEmpty && ["row", "cell", "list item", "image", "text", "button"].contains(named?.role)
            self.init("Delete \(chosen ?? (isThing ? "“\(label)”" : "what is selected \(place)"))?", yes: "Delete", no: "Keep it", needsHand: hand)
        case (.erase, _) where isPress && chosen != nil: self.init("“\(thing ?? "")” \(place), for \(chosen!)?", yes: "Go ahead", no: "Keep it", needsHand: hand)
        case (.erase, .drag): self.init("Drop this on “\(label)”?", yes: "Drop it", no: "Keep it", needsHand: hand)
        case (.quit, .key(let combo)) where combo.key == "q": self.init("Quit \(c.app)?", yes: "Quit", no: "Keep it open")
        case (.quit, _) where c.hasUnsavedWork == true: self.init("Close this \(place)? It has unsaved work.", yes: "Close", no: "Keep it open")
        case (.command, .run(let command)): self.init("Run this command?", detail: command, yes: "Run", no: "Don’t run")
        case (.command, .write(_, let text, _)), (.command, .type(_, let text)): self.init("Run this \(place)?", detail: text, yes: "Run", no: "Don’t run")
        case (.command, .open(let name)): self.init("Open “\(Self.short(name))”? It can run something on your Mac.", yes: "Open", no: "Don’t open")
        case (.command, .key): self.init("Press this key \(place)? It can run a command.", yes: "Press it", no: "Don’t")
        case (.anything, .type(_, let text)): self.init("Type this \(place)?", detail: text, yes: "Type it", no: "Don’t")
        case (.anything, .write(_, let text, _)): self.init("Write this \(place)?", detail: text, yes: "Write it", no: "Don’t")
        case (.anything, .select(_, let option)): self.init("Choose “\(Self.short(option))” \(place)?", yes: "Choose it", no: "Don’t")
        case (.anything, .key(let combo)): self.init("Press \(combo.text) \(place)?", yes: "Press it", no: "Don’t")
        case (.anything, .paste): self.init("Paste \(place)?", yes: "Paste", no: "Don’t")
        case (.substitute, .open(let name)):
            let host = if case .website(let url)? = c.opening { url.host() ?? url.absoluteString } else { "its website" }
            self.init("\(Self.short(name)) isn’t installed. Open \(host) instead?", yes: "Open", no: "Don’t open")
        case (_, .open(let name)): self.init("Open “\(Self.short(name))”?", yes: "Open", no: "Don’t open", needsHand: hand)
        case (_, .slide(_, let percent)):
            let setting = "Set \(thing.map { "“\($0)”" } ?? "a slider") to \(Action.percent(percent)) \(place)?"
            self.init(risk == .unclear ? setting + " I can’t tell what it does." : setting, yes: "Set it", no: "Don’t", needsHand: hand)
        case (.unclear, _): self.init(thing.map { "Press “\($0)” \(place)? I can’t tell what it does." } ?? "Press something \(place)? I can’t tell what it does.", yes: "Press it", no: "Don’t")
        default: self.init(press ?? "Go on \(place)?", yes: thing.flatMap { $0.count <= 18 ? $0 : nil } ?? "Press it", no: "Don’t", needsHand: hand)
        }
        step = thing == nil ? action.line : String(action.line.prefix { $0 != " " })
    }

    private static func kind(of action: Action, _ risk: Risk, _ c: ActionContext) -> String {
        switch (risk, action) {
        case (.send, _): c.sentBefore ? "send the message or the post again" : "send the message or the post"
        case (.substitute, _): "open the website in place of the app"
        case (.erase, _): "delete it"
        case (.quit, .key(let combo)) where combo.key == "q": "close the app"
        case (.quit, _): "close the window"
        case (.command, _): "run the command"
        case (.cover, _): "cover the screen"
        case (.lock, _): "lock this Mac"
        case (_, .open):
            switch c.opening {
            case .website, .link: "open the website"
            case .document: "open the file"
            case .folder: "open the folder"
            default: "open the app"
            }
        case (_, .type), (_, .write), (_, .paste): "write the text"
        case (_, .select): "choose the option"
        case (_, .slide): "set the slider"
        case (_, .key): "press the key"
        default: "press the button"
        }
    }

    private static func to(_ recipients: [String]) -> String {
        let readable = recipients.filter { $0 != ActionContext.unreadable }
        var names = readable.prefix(1).map(short) + (readable.count > 1 ? ["\(readable.count - 1) more"] : [])
        if readable.count < recipients.count { names.append(ActionContext.unreadable) }
        return names.isEmpty ? "" : " to " + names.joined(separator: " and ")
    }

    private static func short(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.cut(to: 60)
    }

    private static let yeses: Set<String> = [
        "yes", "yeah", "yep", "yup", "yes please", "sure", "ok", "okay", "do it", "go ahead", "go for it", "please do", "yes do it", "yes go ahead",
        "send it", "yes send it", "run it", "yes run it", "confirm", "correct", "that's right", "absolutely", "of course",
    ]
    private static let noes: Set<String> = [
        "no", "nope", "no thanks", "no thank you", "don't", "do not", "don't do it", "no don't", "don't send it", "don't send", "keep it", "not now",
        "wait", "cancel", "cancel that", "stop", "never mind", "nevermind", "leave it",
    ]

    public static func answer(_ text: String) -> Bool? {
        let words = Words.normalized(text).joined(separator: " ")
        return noes.contains(words) ? false : yeses.contains(words) && !asks(text) ? true : nil
    }

    public static func asks(_ text: String) -> Bool { text.contains("?") || clauses(of: text).contains(where: RequestKind.isQuestion) }

    public static func agrees(_ text: String) -> Bool {
        let words = Words.normalized(text)
        return answer(text) == true || words.first.map(leadingYeses.contains) == true && words.dropFirst().allSatisfy(agreeing.contains)
    }

    static func turns(_ text: String) -> Bool { !turning.isDisjoint(with: Words.normalized(text)) }

    static func isConditional(_ words: [String]) -> Bool { !conditions.isDisjoint(with: words) || [["long", "as"], ["soon", "as"]].contains { Words.appears($0, in: words) } }

    private static func namesALaterTime(_ words: [String]) -> Bool {
        let isAtAnHour = words.indices.dropLast().contains { ["at", "by", "around"].contains(words[$0]) && Words.number([words[$0 + 1]]) != nil && !words[($0 + 2)...].starts(with: ["percent"]) }
        return isAtAnHour || words.contains { laterTimes.contains(String($0.prefix { $0 != "'" })) }
    }

    static func goesOn(_ text: String) -> Bool {
        let words = Set(Words.normalized(text))
        return agrees(text) || !words.isDisjoint(with: goingOn) && words.isSubset(of: goingOn.union(leadingYeses).union(agreeing).union(resuming))
    }

    private static let leadingYeses: Set<String> = ["yes", "yeah", "yep", "yup", "sure", "ok", "okay"]
    private static let leadingNoes: Set<String> = ["no", "nope", "nah"]
    static let agreeing: Set<String> = ["you", "can", "please", "go", "ahead", "and", "do", "it", "that", "this", "just", "now", "then"]
    private static let goingOn: Set<String> = ["go", "continue", "proceed", "resume", "carry", "keep", "pick", "finish"]
    private static let resuming: Set<String> = ["on", "going", "up", "where", "left", "off", "with", "the", "rest", "task", "i'm", "done", "thanks"]
    private static let turning: Set<String> = [
        "no", "not", "don't", "dont", "can't", "cant", "won't", "never", "but", "wait", "stop", "cancel", "instead", "except", "only",
    ]
    private static let conditions: Set<String> = ["if", "unless", "until", "till", "when", "whenever", "while", "once", "after", "before", "provided", "providing", "assuming", "supposing", "depending", "depends"]
    private static let laterTimes: Set<String> = [
        "later", "soon", "next", "eventually", "afterwards", "tomorrow", "tonight", "morning", "noon", "afternoon", "evening", "midnight", "weekend", "minute", "minutes", "hour", "hours",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
    ]
    private static let subjects: Set<String> = ["it", "it's", "its", "that's", "there", "there's", "you", "you're", "nothing"]
    private static let pointing: Set<String> = ["one", "ones", "other", "another", "else", "wrong", "different"]

    public func answer(_ text: String) -> Bool? {
        if let plain = Self.answer(text) { return plain }
        guard !Self.asks(text), target.isNamedWhole(in: text) else { return nil }
        let words = Self.words(text), step = self.text.prefixMatch(of: /(?:“[^”]*”|[^“?])*\?/)?.output ?? self.text[...]
        let asked = Set(Self.words(step + " " + yes)).union(Self.agreeing).subtracting(Self.turning)
        if let first = words.first, Self.leadingYeses.contains(first), words.dropFirst().allSatisfy(asked.contains) { return true }
        return asksForItself(text, within: asked) ? true : nil
    }

    private func asksForItself(_ text: String, within asked: Set<String>) -> Bool {
        let isPress = self.text.hasPrefix("Press ")
        let control = isPress ? self.text.firstMatch(of: /“([^”]+)”/).map { String($0.output.1) } : nil
        let steps = Set(Words.normalized(yes + " " + (control ?? ""))).subtracting(Self.agreeing).union(isPress ? RequestKind.pressing : [])
        let allowed = asked.union(RequestKind.pressing).union(["the", "button"]).subtracting(["then"])
        let clauses = Self.clauses(of: text)
        func isAsking(_ clause: [String]) -> Bool {
            let clause = clause.last == "then" ? clause.dropLast() : clause[...]
            return clause.allSatisfy(allowed.contains) && clause.contains(where: steps.contains)
        }
        func isLead(_ clause: [String]) -> Bool { clause.count == 1 && Self.leadingYeses.union(Self.leadingNoes).contains(clause[0]) }
        func isRefusal(_ clause: [String]) -> Bool { clause.count == 1 && Self.leadingNoes.contains(clause[0]) }
        func isFact(_ clause: [String]) -> Bool {
            Self.subjects.contains(clause[0]) && !isAsking(clause) && !clause.contains(where: Self.turning.subtracting(["no", "not"]).union(Self.pointing).contains) && !clause.contains(where: RequestKind.asks)
                && !Self.isConditional(clause) && !Self.namesALaterTime(clause)
        }
        let isCorrected = clauses.first.map(isRefusal) ?? false
        return clauses.contains(where: isAsking) && clauses.allSatisfy { isAsking($0) || isLead($0) || isFact($0) } && !clauses.dropFirst().contains(where: isRefusal) && (!isCorrected || clauses.contains(where: isFact))
    }

    static func words(_ text: String) -> [String] { Words.normalized(text.replacing("%", with: " percent")) }

    private static func clauses(of text: String) -> [[String]] {
        let clauses = text.split(separator: /[,!?;:]|\.(?=\s|$)/).map { words(String($0)) }.filter { !$0.isEmpty }
        guard let first = clauses.first, first.count > 1, leadingYeses.union(leadingNoes).contains(first[0]) else { return clauses }
        return [[first[0]], Array(first.dropFirst())] + clauses.dropFirst()
    }
}
