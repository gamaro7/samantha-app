import Foundation

public struct Snapshot: Equatable, Sendable {
    public struct Control: Equatable, Sendable {
        public struct Spot: Equatable, Sendable {
            public let x: Int, y: Int
            public init(x: Int, y: Int) { (self.x, self.y) = (x, y) }
        }

        public let number: Int
        public let role: String
        public let label: String
        public let value: String?
        public let isEnabled: Bool
        public let at: Spot?
        let near: String

        public init(_ number: Int, _ role: String, _ label: String, value: String? = nil, isEnabled: Bool = true, at: Spot? = nil, near: String = "") {
            self.number = number
            self.role = role
            self.label = label
            self.value = value
            self.isEnabled = isEnabled
            self.at = at
            self.near = near
        }
    }

    static let maxControls = 1_000
    public static let unread = "Controls: not read yet"
    public static let page = "page"
    static let maxLabel = 80
    static let maxValue = 200

    public var app: String
    public var window: String
    public var focused: Int?
    public var controls: [Control]
    var unlisted = 0
    var isPartial = false
    public var isMacAsking = false
    public var textDigest = 0
    public var imageSize: (width: Int, height: Int)? {
        get { size.map { ($0.width, $0.height) } }
        set { size = newValue.map { Size(width: $0.width, height: $0.height) } }
    }
    private var size: Size?
    private struct Size: Equatable, Sendable { let width: Int, height: Int }

    public init(app: String, window: String, focused: Int? = nil, controls: [Control] = []) {
        self.app = app
        self.window = window
        self.focused = focused
        self.controls = controls
    }

    public var count: Int { controls.count + unlisted }

    public var text: String {
        var lines = [place]
        if isMacAsking { lines.append(SafetyGate.yoursToAnswer + ". Tell them if the task waits for it.") }
        if isPartial { lines.append(Self.partial) }
        if let size { lines.append(Self.screenshot((size.width, size.height))) }
        lines.append(count == 0 ? Self.noControls : "Controls: get their numbers with find")
        lines += controls.filter { $0.number == focused }.map { Self.line($0, isFocused: true) }
        return lines.joined(separator: "\n")
    }

    public static func line(_ control: Control, isFocused: Bool = false) -> String {
        var line = "#\(control.number) \(control.role) \(quote(control.label, maxLabel))"
        if let value = control.value, !value.isEmpty { line += " = \(quote(value, maxValue))" }
        if !control.near.isEmpty { line += " near \(quote(control.near, maxLabel))" }
        if !control.isEnabled { line += ", greyed out" }
        if isFocused { line += " focused" }
        if let at = control.at { line += " @\(at.x),\(at.y)" }
        return line
    }

    public static func named(_ number: Int, _ label: String) -> String { "#\(number)" + (label.isEmpty ? "" : " “\(label)”") }

    public static func greyedOut(_ number: Int, _ label: String) -> String {
        "\(named(number, label)) is greyed out, so this likely changed nothing. Something else has to change first. Do that only if it is part of what the user asked, otherwise tell them what it is. Say it is done only if you see that it changed."
    }

    static let noControls = "Controls: none found"
    public static let mostFound = 100

    public static func searches(in words: String) -> [String] {
        let parts = words.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return parts.isEmpty ? [words] : parts
    }

    public static func found(_ controls: [Control], of count: Int, focused: Int?, for words: String) -> String {
        guard !controls.isEmpty else { return "Nothing in this window matches “\(words)”." }
        let more = count > controls.count ? ["\(count - controls.count) more match. Use more words."] : []
        return (controls.map { line($0, isFocused: $0.number == focused) } + more).joined(separator: "\n")
    }

    static let partial = "Only part of this window could be read, because the app stopped answering."
    static func screenshot(_ size: (width: Int, height: Int)) -> String { "Screenshot: \(size.width) x \(size.height) pixels" }
    public static func pictureOnly(_ size: (width: Int, height: Int)) -> String { screenshot(size) + "\n" + noControls }

    public var place: String { "App: \(Self.quote(app, Self.maxLabel)), window: \(Self.quote(window, Self.maxLabel))" }

    public static func turn(_ request: String, on screen: String, results: [String] = [], at time: Date? = nil, learned: String = "", goal: String = "", you: String = "", heard: String = "", greeting: String = "") -> String {
        var parts = time.map { ["Now\n\(LocalTime.now($0))"] } ?? []
        if !you.isEmpty { parts.append("You\n\(you)") }
        if !goal.isEmpty { parts.append("Goal\n\(goal)") }
        if !learned.isEmpty { parts.append("Learned\n\(learned)") }
        parts.append("Screen\n\(screen)")
        if !results.isEmpty { parts.append("Results\n\(results.joined(separator: "\n"))") }
        if !heard.isEmpty { parts.append("Heard\n\(heard)") }
        if !greeting.isEmpty { parts.append("Greeting\n\(greeting)") }
        parts.append("Speak English, whatever the language below")
        parts.append("User said\n\(quote(request, 4_000))")
        return parts.joined(separator: "\n\n")
    }

    public static func result(of line: String, _ result: String) -> String {
        "\(called(line)): \(result.replacing("\n", with: "\n  "))"
    }

    public static func called(_ line: String) -> String { line.cut(to: 120) }

    public static func openedList(_ options: [String], number: Int) -> String {
        "This opened the list, and nothing is chosen yet. Choose with select #\(number) and one of: \(quote(options.joined(separator: ", "), 600))"
    }

    private static let mostHeld = 20, longestHeld = 370

    public static func holding(_ titles: [String], closestTo name: String) -> String {
        let wanted = Words.normalized(name), titles = titles.filter { !$0.allSatisfy(\.isWhitespace) }
        let whole = titles.filter { $0.unicodeScalars.count <= maxLabel }
            .map { title in (quoted: quote(title, maxLabel), likeness: wanted.count { ScreenTree.matches([$0], [title]) }) }
        var shown: [String] = [], length = 0
        for (title, _) in whole.sorted(by: { $0.likeness > $1.likeness }) where shown.count < mostHeld && length + title.unicodeScalars.count <= longestHeld {
            shown.append(title)
            length += title.unicodeScalars.count + 2
        }
        guard !shown.isEmpty else { return "" }
        return "It has: \(shown.joined(separator: ", "))\(shown.count < titles.count ? ", and \(titles.count - shown.count) more" : "")."
    }

    public static func quote(_ text: String, _ limit: Int) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let data = try? encoder.encode(text.cut(to: limit)) else { return "\"\"" }
        return String(decoding: data, as: UTF8.self)
            .replacing("\u{2028}", with: "\\u2028").replacing("\u{2029}", with: "\\u2029")
    }
}
