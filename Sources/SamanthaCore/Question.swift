import Foundation

/// How an action went.
public enum ActionOutcome: Sendable {
    case done
    /// What was asked to be read.
    case text(String)
    case problem(String)
    /// The app was closed or is frozen, so there is no point in going on.
    case lost(String)
    /// It needs a yes. `go` carries on from there.
    case question(Question, go: @Sendable () async -> ActionOutcome)
}

/// What Samantha asks before something risky. Without an answer it doesn't happen.
public struct Question: Hashable, Sendable {
    public let text: String
    /// What would be sent or run, word for word.
    public let detail: String?
    public let yes: String, no: String
    /// Only a click or a key press counts as a yes.
    public let needsHand: Bool

    public init(_ text: String, detail: String? = nil, yes: String, no: String, needsHand: Bool = false) {
        (self.text, self.detail, self.yes, self.no, self.needsHand) = (text, detail, yes, no, needsHand)
    }

    /// Names only what is really on screen, so a tricked AI can't make it sound harmless.
    public init(about action: Action, _ risk: Risk, _ c: ActionContext) {
        let place = c.site.flatMap { $0.isEmpty ? nil : "on \($0)" } ?? "in \(c.app)"
        let named = switch action {
        case .select, .drag: c.destination ?? c.target
        case .key: c.focus ?? c.defaultButton
        default: c.target
        }
        let label = Self.short(named?.label ?? "")
        let menu: String? = if case .menu(let path) = action { path.last.map(Self.short) } else { nil }
        let thing = menu ?? (label.isEmpty ? nil : label)
        let press = thing.map { "Press “\($0)” \(place)?" }
        let chosen = c.selection.flatMap { $0.name.isEmpty ? nil : "“\(Self.short($0.name))”" + ($0.count > 1 ? " and \($0.count - 1) more" : "") }
        let hand = risk.needsHand
        switch (risk, action) {
        case (.send, .write(_, let text, _)):
            self.init("Send this\(Self.to(c.recipients)) \(place)?", detail: text, yes: "Send", no: "Don’t send")
        case (.send, .press), (.send, .click), (.send, .menu): self.init(press ?? "Send this \(place)?", yes: "Send", no: "Don’t send")
        case (.send, _): self.init("Send this\(Self.to(c.recipients)) \(place)?", yes: "Send", no: "Don’t send")
        case (.erase, .key):
            // The keyboard can also be in a whole list, whose name says nothing.
            let isThing = !label.isEmpty && ["row", "cell", "list item", "image", "text", "button"].contains(named?.role)
            self.init("Delete \(chosen ?? (isThing ? "“\(label)”" : "what is selected \(place)"))?", yes: "Delete", no: "Keep it", needsHand: hand)
        case (.erase, .menu) where chosen != nil: self.init("“\(thing ?? "")” \(place), for \(chosen!)?", yes: "Go ahead", no: "Keep it", needsHand: hand)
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
        case (_, .open(let name)): self.init("Open “\(Self.short(name))”?", yes: "Open", no: "Don’t open", needsHand: hand)
        case (.unclear, _): self.init(thing.map { "Press “\($0)” \(place)? I can’t tell what it does." } ?? "Press something \(place)? I can’t tell what it does.", yes: "Press it", no: "Don’t")
        default: self.init(press ?? "Go on \(place)?", yes: thing.flatMap { $0.count <= 18 ? $0 : nil } ?? "Press it", no: "Don’t", needsHand: hand)
        }
    }

    private static func to(_ recipients: [String]) -> String {
        switch recipients.count {
        case 0: ""
        case 1: " to \(short(recipients[0]))"
        default: " to \(short(recipients[0])) and \(recipients.count - 1) more"
        }
    }

    /// One short line, whatever a website calls its buttons.
    private static func short(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > 60 ? line.prefix(59) + "…" : line
    }

    // MARK: - The spoken answer

    private static let yeses: Set<String> = [
        "yes", "yeah", "yep", "yup", "yes please", "sure", "ok", "okay", "do it", "go ahead", "go for it", "please do", "yes do it", "yes go ahead",
        "send it", "yes send it", "run it", "yes run it", "confirm", "correct", "that's right", "absolutely", "of course",
    ]
    private static let noes: Set<String> = [
        "no", "nope", "no thanks", "no thank you", "don't", "do not", "don't do it", "no don't", "don't send it", "don't send", "keep it", "not now",
        "wait", "cancel", "cancel that", "stop", "never mind", "nevermind", "leave it",
    ]

    /// Nil when it is something else, such as a new request.
    public static func answer(_ text: String) -> Bool? {
        let words = Words.normalized(text).joined(separator: " ")
        return yeses.contains(words) ? true : noes.contains(words) ? false : nil
    }
}
