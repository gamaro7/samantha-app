import AppKit
import SamanthaCore

@MainActor
public final class InputMonitor {
    public enum Event: Sendable { case stop, takeover }

    static let distance: CGFloat = 24
    static let grace = Duration.milliseconds(700)

    private let tell: (Event) -> Void
    private var keys: [Any] = [], hands: Any?
    private var escape = EscapeTwice()
    private var moved: CGFloat = 0, since = ContinuousClock.now

    public init(tell: @escaping (Event) -> Void) { self.tell = tell }

    public var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            keys.forEach(NSEvent.removeMonitor)
            keys = []
            guard isOn else { isWorking = false; return }
            escape = EscapeTwice()
            if let monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] in self?.key($0) }) { keys.append(monitor) }
            if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] in self?.key($0); return $0 }) { keys.append(monitor) }
        }
    }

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
