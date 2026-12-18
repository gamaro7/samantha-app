import AppKit
import SamanthaCore

@MainActor
public final class InputMonitor {
    public enum Event: Sendable { case stop, takeover }

    static let distance: CGFloat = 24
    static let grace = Duration.milliseconds(700)

    private let tell: (Event) -> Void
    private var keys: CFMachPort?, hands: Any?
    private var escape = EscapeTwice()
    private var moved: CGFloat = 0, since = ContinuousClock.now

    public var hers: (code: Int64, modifiers: NSEvent.ModifierFlags)?

    public init(tell: @escaping (Event) -> Void) { self.tell = tell }

    public var isBusy = false {
        didSet { if isBusy != oldValue { watch() } }
    }

    public var isWorking = false {
        didSet { if isWorking != oldValue { watch() } }
    }

    private func watch() {
        hands.map(NSEvent.removeMonitor)
        hands = nil
        if isWorking {
            (moved, since) = (0, .now)
            let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .scrollWheel]
            hands = NSEvent.addGlobalMonitorForEvents(matching: kinds) { [weak self] in self?.hand($0) }
        }
        let holdsKeys = isBusy || isWorking
        guard holdsKeys != (keys != nil) else { return }
        keys.map { CFMachPortInvalidate($0) }
        (keys, escape) = (holdsKeys ? takeKeys() : nil, EscapeTwice())
    }

    private func takeKeys() -> CFMachPort? {
        let kinds = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: kinds,
                callback: { _, kind, event, me in
                    let key = Key(
                        kind: kind, code: event.getIntegerValueField(.keyboardEventKeycode), modifiers: Key.modifiers(of: event),
                        isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0, isOwn: isOwn(event))
                    let keeps = MainActor.assumeIsolated { Unmanaged<InputMonitor>.fromOpaque(me!).takeUnretainedValue().keeps(key) }
                    return keeps ? .passUnretained(event) : nil
                }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return tap
    }

    private struct Key {
        let kind: CGEventType, code: Int64, modifiers: NSEvent.ModifierFlags, isRepeat: Bool, isOwn: Bool

        static func modifiers(of event: CGEvent) -> NSEvent.ModifierFlags {
            NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue)).intersection([.control, .option, .shift, .command])
        }
    }

    private func keeps(_ key: Key) -> Bool {
        if key.kind == .tapDisabledByTimeout || key.kind == .tapDisabledByUserInput, let keys { CGEvent.tapEnable(tap: keys, enable: true) }
        let isHers = hers.map { $0.code == key.code && $0.modifiers == key.modifiers } == true
        guard key.kind == .keyDown || key.kind == .keyUp, !key.isOwn, !isHers else { return true }
        let isEscape = key.code == 53
        if key.kind == .keyDown, !key.isRepeat, escape.pressed(isEscape: isEscape) { DispatchQueue.main.async { self.tell(.stop) } }
        if !isEscape, key.kind == .keyDown, isWorking { DispatchQueue.main.async { self.takeOver() } }
        return !isEscape
    }

    private func hand(_ event: NSEvent) {
        guard event.cgEvent.map(isOwn) != true else { return }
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

private func isOwn(_ event: CGEvent) -> Bool { event.getIntegerValueField(.eventSourceUserData) == OwnInput.mark }
