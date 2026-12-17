import AppKit
import SamanthaCore

/// Watches for the user's own keys and mouse while Samantha is awake: Esc twice stops her, and while she works, any
/// other use of the keyboard or mouse takes over. Her own events are marked, and ignored.
@MainActor
public final class InputMonitor {
    public enum Event: Sendable { case stop, takeover }

    /// How far the mouse has to move. A nudge of the desk isn't a takeover.
    static let distance: CGFloat = 24
    /// Moving the mouse away after clicking an answer isn't one either.
    static let grace = Duration.milliseconds(700)

    private let tell: (Event) -> Void
    private var keys: [Any] = [], hands: Any?
    private var escape = EscapeTwice()
    private var moved: CGFloat = 0, since = ContinuousClock.now

    public init(tell: @escaping (Event) -> Void) { self.tell = tell }

    /// On while she is awake. Needs Accessibility, and does nothing without it.
    public var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            keys.forEach(NSEvent.removeMonitor)
            keys = []
            guard isOn else { isWorking = false; return }
            escape = EscapeTwice()
            if let monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] in self?.key($0) }) { keys.append(monitor) }
            // The same keys while her own pill has the keyboard.
            if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] in self?.key($0); return $0 }) { keys.append(monitor) }
        }
    }

    /// On while she does something that takes longer than a moment.
    public var isWorking = false {
        didSet {
            guard isWorking != oldValue else { return }
            hands.map(NSEvent.removeMonitor)
            (hands, moved, since) = (nil, 0, .now)
            guard isWorking else { return }
            let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .scrollWheel]
            hands = NSEvent.addGlobalMonitorForEvents(matching: kinds) { [weak self] in self?.hand($0) }
        }
    }

    private static func isOwn(_ event: NSEvent) -> Bool { event.cgEvent?.getIntegerValueField(.eventSourceUserData) == OwnInput.mark }

    private func key(_ event: NSEvent) {
        guard !Self.isOwn(event), !event.isARepeat else { return }
        if escape.pressed(isEscape: event.keyCode == 53) { tell(.stop) } else if event.keyCode != 53 { takeOver() }
    }

    private func hand(_ event: NSEvent) {
        guard !Self.isOwn(event) else { return }
        if event.type == .mouseMoved {
            guard .now - since > Self.grace else { return }
            moved += hypot(event.deltaX, event.deltaY)
            guard moved >= Self.distance else { return }
        }
        takeOver()
    }

    private func takeOver() {
        guard isWorking else { return }
        isWorking = false
        tell(.takeover)
    }
}
