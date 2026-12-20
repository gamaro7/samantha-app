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
        let isEnabled: Bool
        public let at: Spot?

        public init(_ number: Int, _ role: String, _ label: String, value: String? = nil, isEnabled: Bool = true, at: Spot? = nil) {
            self.number = number
            self.role = role
            self.label = label
            self.value = value
            self.isEnabled = isEnabled
            self.at = at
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

    public var text: String {
        var lines = [place]
        if isPartial { lines.append(Self.partial) }
        if let size { lines.append(Self.screenshot((size.width, size.height))) }
        if controls.isEmpty {
            lines.append(Self.noControls)
        } else {
            lines.append(unlisted > 0 ? "Controls (\(unlisted) more not listed):" : "Controls:")
            lines += controls.prefix(Self.maxControls).map { Self.line($0, isFocused: $0.number == focused) }
        }
        return lines.joined(separator: "\n")
    }

    public static func line(_ control: Control, isFocused: Bool = false) -> String {
        var line = "#\(control.number) \(control.role) \(quote(control.label, maxLabel))"
        if let value = control.value, !value.isEmpty { line += " = \(quote(value, maxValue))" }
        if !control.isEnabled { line += " off" }
        if isFocused { line += " focused" }
        if let at = control.at { line += " @\(at.x),\(at.y)" }
        return line
    }

    static let noControls = "Controls: none found"
    static let partial = "Only part of this window could be read, because the app stopped answering."
    static func screenshot(_ size: (width: Int, height: Int)) -> String { "Screenshot: \(size.width) x \(size.height) pixels" }
    public static func pictureOnly(_ size: (width: Int, height: Int)) -> String { screenshot(size) + "\n" + noControls }

    public var place: String { "App: \(Self.quote(app, Self.maxLabel)), window: \(Self.quote(window, Self.maxLabel))" }

    public static func turn(_ request: String, on screen: String, results: [String] = [], at time: Date? = nil, learned: String = "", goal: String = "") -> String {
        var parts = time.map { ["Now\n\(LocalTime.now($0))"] } ?? []
        if !goal.isEmpty { parts.append("Goal\n\(goal)") }
        if !learned.isEmpty { parts.append("Learned\n\(learned)") }
        parts.append("Screen\n\(screen)")
        if !results.isEmpty { parts.append("Results\n\(results.joined(separator: "\n"))") }
        parts.append("User said\n\(quote(request, 4_000))")
        return parts.joined(separator: "\n\n")
    }

    public static func result(of line: String, _ result: String) -> String {
        "\(called(line)): \(result.replacing("\n", with: "\n  "))"
    }

    public static func called(_ line: String) -> String { line.cut(to: 120) }

    public static func quote(_ text: String, _ limit: Int) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let data = try? encoder.encode(text.cut(to: limit)) else { return "\"\"" }
        return String(decoding: data, as: UTF8.self)
            .replacing("\u{2028}", with: "\\u2028").replacing("\u{2029}", with: "\\u2029")
    }
}
