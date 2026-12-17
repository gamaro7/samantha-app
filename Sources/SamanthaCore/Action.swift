/// One thing Samantha can do. Every AI and every instant command produces these, and `SafetyGate` sees each one.
public enum Action: Equatable, Sendable {
    public enum Click: String, Sendable { case left, right, double }
    public enum Direction: String, Sendable { case up, down, left, right }
    public enum Placement: String, Sendable { case left, right, full, front, minimize }

    /// Without a control, whatever is under the pointer.
    case press(control: Int?, Click = .left)
    /// A position in pixels of the last screenshot.
    case click(x: Int, y: Int, Click)
    /// Without a control, wherever the keyboard goes now.
    case type(control: Int?, text: String)
    case key(KeyCombo)
    case scroll(control: Int?, Direction, pixels: Int)
    case drag(fromX: Int, fromY: Int, toX: Int, toY: Int)
    case hover(control: Int)
    case select(control: Int, option: String)
    case read(control: Int)
    case copy
    case paste
    case open(String)
    case menu([String])
    case window(app: String, Placement)
    case wait(milliseconds: Int)
    case write(app: String, text: String, send: Bool)
    case look
    case say(String)
    case ask(String)
    case done(String)
    case point(control: Int, label: String)
    case circle(x: Int, y: Int, radius: Int)
    case arrow(fromX: Int, fromY: Int, toX: Int, toY: Int)
    case clear
    case run(String)
}

public struct KeyCombo: Equatable, Hashable, Sendable {
    public enum Modifier: String, CaseIterable, Sendable { case cmd, shift, opt, ctrl }

    public let modifiers: Set<Modifier>
    /// A single character, or one of `namedKeys`.
    public let key: String

    public static let namedKeys: Set<String> = [
        "return", "enter", "tab", "space", "esc", "delete", "forwarddelete", "up", "down", "left", "right",
        "home", "end", "pageup", "pagedown",
        "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10", "f11", "f12",
    ]

    public init(_ modifiers: Set<Modifier> = [], _ key: String) {
        self.modifiers = modifiers
        self.key = key
    }

    /// Reads `cmd+shift+t`. Returns nil for anything that isn't an exact key name.
    public init?(_ text: String) {
        // The plus key itself: "+" or "cmd++".
        var body = text.lowercased()
        var key: String?
        if body == "+" { (key, body) = ("+", "") } else if body.hasSuffix("++") { (key, body) = ("+", String(body.dropLast(2))) }
        var parts = body.isEmpty ? [] : body.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        if key == nil { key = parts.popLast() }
        guard let key, Self.namedKeys.contains(key) || (key.count == 1 && key != " ") else { return nil }
        var modifiers: Set<Modifier> = []
        for part in parts {
            let name = ["command": "cmd", "option": "opt", "alt": "opt", "control": "ctrl"][part] ?? part
            guard let modifier = Modifier(rawValue: name), modifiers.insert(modifier).inserted else { return nil }
        }
        self.init(modifiers, key)
    }
}
