import AppKit
import SamanthaCore

@MainActor
public final class InputMonitor {
    public enum Event: Sendable { case stop, takeover, touched }

    static let distance: CGFloat = 24
    static let grace = Duration.milliseconds(700)
    static let settling = Duration.milliseconds(1_500)
    static let bump = Duration.seconds(1)
    private static let touches: Set<CGEventType> = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
    private static let moves: Set<CGEventType> = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]

    private enum Hold { case nothing, keys, everything }

    private let tell: (Event) -> Void
    private var tap: CFMachPort?, held = Hold.nothing, hands: Any?, isTouched = false
    private var escape = EscapeTwice()
    private var moved: CGFloat = 0, since = ContinuousClock.now, lastMove = ContinuousClock.now

    public var hers: (code: Int64, modifiers: NSEvent.ModifierFlags)?

    public init(tell: @escaping (Event) -> Void) { self.tell = tell }

    public var isBusy = false {
        didSet { if isBusy != oldValue { watch() } }
    }

    public var isWorking = false {
        didSet { if isWorking != oldValue { watch() } }
    }

    public var isCovered = false {
        didSet {
            if isCovered { (moved, since, isTouched) = (0, .now, false) }
            if isCovered != oldValue { watch() }
        }
    }

    public var isFaceUp = false {
        didSet {
            if isFaceUp { (moved, isTouched) = (0, false) }
            if isFaceUp != oldValue { watch() }
        }
    }

    public var isHolding: Bool { held == .everything }

    private func watch() {
        hands.map(NSEvent.removeMonitor)
        hands = nil
        if isWorking, !isCovered, !isFaceUp {
            (moved, since) = (0, .now)
            let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .scrollWheel]
            hands = NSEvent.addGlobalMonitorForEvents(matching: kinds) { [weak self] in self?.hand($0) }
        }
        let wanted: Hold = isCovered || isFaceUp ? .everything : isBusy || isWorking ? .keys : .nothing
        guard wanted != held else { return }
        tap.map { CFMachPortInvalidate($0) }
        (tap, escape) = (wanted == .nothing ? nil : take(wanted), EscapeTwice())
        held = tap == nil ? .nothing : wanted
    }

    private func take(_ hold: Hold) -> CFMachPort? {
        let kinds = hold == .everything ? CGEventMask.max : CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: kinds,
                callback: { _, kind, event, me in
                    let keeps = MainActor.assumeIsolated { Unmanaged<InputMonitor>.fromOpaque(me!).takeUnretainedValue().keeps(kind, event) }
                    return keeps ? .passUnretained(event) : nil
                }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return tap
    }

    private func keeps(_ kind: CGEventType, _ event: CGEvent) -> Bool {
        if kind == .tapDisabledByTimeout || kind == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        if held == .everything { return covering(kind, event) }
        return keeps(Key(
            kind: kind, code: event.getIntegerValueField(.keyboardEventKeycode), modifiers: Key.modifiers(of: event),
            isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0, isOwn: isOwn(event)))
    }

    private func covering(_ kind: CGEventType, _ event: CGEvent) -> Bool {
        if isOwn(event) || !isCovered && kind.rawValue == NSEvent.EventType.systemDefined.rawValue { return true }
        if !isCovered, Self.moves.contains(kind) {
            if .now - lastMove > Self.bump { moved = 0 }
            lastMove = .now
        }
        if Self.moves.contains(kind) { moved += hypot(event.getDoubleValueField(.mouseEventDeltaX), event.getDoubleValueField(.mouseEventDeltaY)) }
        let isTouch = Self.touches.contains(kind) || Self.moves.contains(kind) && moved >= Self.distance
        if isTouch, !isTouched, !isCovered || .now - since > Self.settling {
            isTouched = true
            DispatchQueue.main.async { self.tell(.touched) }
        }
        return false
    }

    private struct Key {
        let kind: CGEventType, code: Int64, modifiers: NSEvent.ModifierFlags, isRepeat: Bool, isOwn: Bool

        static func modifiers(of event: CGEvent) -> NSEvent.ModifierFlags {
            NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue)).intersection([.control, .option, .shift, .command])
        }
    }

    private func keeps(_ key: Key) -> Bool {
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
