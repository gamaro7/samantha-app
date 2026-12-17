import Foundation

/// What is on screen at one moment, in the form an AI reads.
public struct Snapshot: Equatable, Sendable {
    public struct Control: Equatable, Sendable {
        public let number: Int
        /// A plain word such as `button` or `text field`.
        public let role: String
        public let label: String
        public let value: String?
        public let isEnabled: Bool

        public init(_ number: Int, _ role: String, _ label: String, value: String? = nil, isEnabled: Bool = true) {
            self.number = number
            self.role = role
            self.label = label
            self.value = value
            self.isEnabled = isEnabled
        }
    }

    public static let maxControls = 120
    /// The role of a whole web page, which can only be read.
    public static let page = "page"
    static let maxLabel = 80
    static let maxValue = 200

    public var app: String
    public var window: String
    public var focused: Int?
    public var controls: [Control]
    /// Pixel size of the screenshot sent with this snapshot.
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

    /// Everything that comes from the screen is quoted as a JSON string, so a page can't fake a new line or section.
    public var text: String {
        var lines = [place]
        if let size { lines.append("Screenshot: \(size.width) x \(size.height) pixels") }
        if controls.isEmpty {
            lines.append("Controls: none found")
        } else {
            lines.append("Controls:")
            lines += controls.prefix(Self.maxControls).map { control in
                var line = "#\(control.number) \(control.role) \(Self.quote(control.label, Self.maxLabel))"
                if let value = control.value, !value.isEmpty { line += " = \(Self.quote(value, Self.maxValue))" }
                if !control.isEnabled { line += " off" }
                if control.number == focused { line += " focused" }
                return line
            }
        }
        return lines.joined(separator: "\n")
    }

    /// The app and window only: all that goes with plain conversation.
    public var place: String { "App: \(Self.quote(app, Self.maxLabel)), window: \(Self.quote(window, Self.maxLabel))" }

    /// One turn as the AI reads it. The request comes last, after what is on screen.
    public static func turn(_ request: String, on screen: String, results: [String] = []) -> String {
        var parts = ["Screen\n\(screen)"]
        if !results.isEmpty { parts.append("Results\n\(results.joined(separator: "\n"))") }
        parts.append("User said\n\(quote(request, 4_000))")
        return parts.joined(separator: "\n\n")
    }

    public static func quote(_ text: String, _ limit: Int) -> String {
        let short = text.count > limit ? text.prefix(limit - 1) + "…" : Substring(text)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let data = try? encoder.encode(String(short)) else { return "\"\"" }
        // JSON leaves these two line separators as they are.
        return String(decoding: data, as: UTF8.self)
            .replacing("\u{2028}", with: "\\u2028").replacing("\u{2029}", with: "\\u2029")
    }
}
