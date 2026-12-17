/// One shortcut, three uses: tap to talk, hold to push to talk, tap twice to type.
public struct ShortcutGesture: Sendable {
    public enum Meaning: Equatable, Sendable {
        /// Start listening. Given at once, because waiting to see what follows would cost time.
        case talk
        /// A held shortcut was let go.
        case finish
        case type
    }

    static let hold = Duration.milliseconds(300)
    static let betweenTaps = Duration.milliseconds(350)

    private var pressed: ContinuousClock.Instant?
    private var lastTap: ContinuousClock.Instant?

    public init() {}

    public mutating func press(at now: ContinuousClock.Instant = .now) -> Meaning? {
        guard pressed == nil else { return nil }
        if let tap = lastTap, now - tap <= Self.betweenTaps {
            lastTap = nil
            return .type
        }
        pressed = now
        return .talk
    }

    public mutating func release(at now: ContinuousClock.Instant = .now) -> Meaning? {
        guard let start = pressed else { return nil }
        pressed = nil
        if now - start >= Self.hold { return .finish }
        lastTap = now
        return nil
    }
}
