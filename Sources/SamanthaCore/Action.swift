public enum Action: Equatable, Sendable {
    public enum Click: String, Sendable { case left, right, double }
    public enum Direction: String, Sendable { case up, down, left, right }
    public enum Placement: String, CaseIterable, Sendable { case left, right, full, front, minimize, fullScreen = "fullscreen", windowed }

    case press(control: Int?, Click = .left)
    case click(x: Int, y: Int, Click)
    case type(control: Int?, text: String)
    case key(KeyCombo)
    case scroll(control: Int?, Direction, pixels: Int)
    case glide(control: Int?, Glide)
    case drag(fromX: Int, fromY: Int, toX: Int, toY: Int)
    case hover(control: Int)
    case select(control: Int, option: String)
    case slide(control: Int, percent: Double)
    case read(control: Int)
    case copy
    case paste
    case open(String)
    case settings(SettingsPane?)
    case menu([String])
    case window(app: String, Placement)
    case wait(milliseconds: Int)
    case write(app: String, text: String, send: Bool)
    case look
    case find(String)
    case say(String)
    case ask(String)
    case done(String)
    case ignore
    case resume
    case point(control: Int, label: String)
    case circle(x: Int, y: Int, radius: Int)
    case arrow(fromX: Int, fromY: Int, toX: Int, toY: Int)
    case clear
    case run(String)
    case history(from: String, to: String, search: String)
    case until(String)
    case face(FaceWish)
    case learn(when: String, how: String)
    case goal(String, left: String)
    case cover, lock
    case unlock
}

public struct KeyCombo: Equatable, Hashable, Sendable {
    public enum Modifier: String, CaseIterable, Sendable {
        case cmd, shift, opt, ctrl

        static let named: [String: Modifier] = [
            "cmd": .cmd, "command": .cmd, "shift": .shift, "opt": .opt, "option": .opt, "alt": .opt, "ctrl": .ctrl, "control": .ctrl,
        ]
    }

    public let modifiers: Set<Modifier>
    public let key: String

    static let namedKeys: Set<String> = [
        "return", "enter", "tab", "space", "esc", "delete", "forwarddelete", "up", "down", "left", "right",
        "home", "end", "pageup", "pagedown",
        "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10", "f11", "f12",
    ]

    static let otherNames: [String: String] = [
        "escape": "esc", "backspace": "delete", "spacebar": "space", "plus": "+", "minus": "-", "comma": ",", "period": ".", "slash": "/",
    ]
    private static let writtenNames = otherNames.merging([
        "bracketleft": "[", "leftbracket": "[", "bracketright": "]", "rightbracket": "]", "equal": "=", "equals": "=", "dot": ".",
        "backslash": "\\", "semicolon": ";", "quote": "'", "apostrophe": "'", "backquote": "`", "grave": "`", "backtick": "`",
        "arrowup": "up", "arrowdown": "down", "arrowleft": "left", "arrowright": "right",
        "uparrow": "up", "downarrow": "down", "leftarrow": "left", "rightarrow": "right",
    ]) { $1 }

    private static func plain(_ name: String) -> String {
        let joined = name.count == 1 ? name : name.replacing(/[_\- ]/, with: "")
        return writtenNames[joined] ?? joined
    }

    public init(_ modifiers: Set<Modifier> = [], _ key: String) {
        self.modifiers = modifiers
        self.key = key
    }

    public init?(_ text: String) {
        var body = text.lowercased()
        var key: String?
        if body == "+" { (key, body) = ("+", "") } else if body.hasSuffix("++") { (key, body) = ("+", String(body.dropLast(2))) }
        var parts = body.isEmpty ? [] : body.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        if key == nil { key = parts.popLast() }
        guard let key = key.map(Self.plain), Self.namedKeys.contains(key) || (key.count == 1 && key != " ") else { return nil }
        var modifiers: Set<Modifier> = []
        for part in parts {
            guard let modifier = Modifier.named[part], modifiers.insert(modifier).inserted else { return nil }
        }
        self.init(modifiers, key)
    }
}
