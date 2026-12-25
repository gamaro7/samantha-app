public struct ControlRules: Codable, Equatable, Sendable {
    public var asksEveryTime = false
    public var onlyApp: String?
    public var mayRunCommands = false
    public var neverSeen: Set<String> = []
    public var isSlow = false
    public var goesBack = true

    public init() {}
}

extension Action {
    public var acts: Bool {
        switch self {
        case .say, .ask, .done, .ignore, .resume, .look, .find, .wait, .point, .circle, .arrow, .clear, .read, .hover, .history, .until, .face, .learn, .goal, .unlock: false
        default: true
        }
    }

    public var isArranging: Bool { if case .window(_, let place) = self { place != .front } else { false } }

    var changes: Bool {
        switch self {
        case .scroll, .glide, .copy, .window, .settings, .cover, .lock: false
        default: acts
        }
    }

    public var touchesTheAppInFront: Bool { if case .open = self { false } else { changes } }
}
