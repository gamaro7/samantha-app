/// What the user set in Settings under Control. It can make the gate stricter. The one thing it can open up is
/// `run`, and that still asks each time.
public struct ControlRules: Codable, Equatable, Sendable {
    /// Ask before everything that changes something, not only before what is risky.
    public var asksEveryTime = false
    /// The only app she may do anything in. Nil for any.
    public var onlyApp: String?
    public var mayRunCommands = false
    /// Apps she never looks at, by bundle identifier. Password managers are always among them.
    public var neverSeen: Set<String> = []
    /// Shows each place for a moment before she acts there.
    public var isSlow = false
    /// After writing in another app, the one the user was in comes back to the front.
    public var goesBack = true

    public init() {}
}

extension Action {
    /// Whether it does something in an app. Looking, pointing things out and talking don't.
    var acts: Bool {
        switch self {
        case .say, .ask, .done, .look, .wait, .point, .circle, .arrow, .clear, .read, .hover: false
        default: true
        }
    }

    /// Whether it can change something, so not scrolling or copying.
    var changes: Bool {
        switch self {
        case .scroll, .copy, .window: false
        default: acts
        }
    }
}
