import AppKit
import SamanthaCore

@MainActor
public final class InputMonitor {
    public enum Event: Sendable { case stop, takeover, touched }

    private static let justNow = 1.0
    private static let touches: Set<CGEventType> = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
    private static let moves: Set<CGEventType> = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]

    private enum Hold { case nothing, keys, everything }

    private let tell: (Event) -> Void
    private var tap: CFMachPort?, held = Hold.nothing, hands: Any?, touch: Touch?
    private var escape = EscapeTwice()
    private var isAfterClick = false

    public var hers: (code: Int64, modifiers: NSEvent.ModifierFlags)?

    public init(tell: @escaping (Event) -> Void) { self.tell = tell }

    public var isBusy = false {
        didSet { if isBusy != oldValue { watch(isFresh: isBusy && !isWorking) } }
    }

    public var isWorking = false {
        didSet { if isWorking != oldValue { watch(isFresh: isWorking && !isBusy) } }
    }

    public var isCovered = false {
        didSet {
            if isCovered { touch = Touch(at: .now, after: .covering) }
            if isCovered != oldValue { watch() }
        }
    }

    public var isFaceUp = false {
        didSet {
            if isFaceUp { touch = Touch(at: .now, after: isCovered ? .covering : .nothing) }
            if isFaceUp != oldValue { watch() }
        }
    }

    public var isHolding: Bool { held == .everything }

    private func watch(isFresh: Bool = false) {
        if isFresh { isAfterClick = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .leftMouseUp) < Self.justNow }
        hands.map(NSEvent.removeMonitor)
        hands = nil
        if isWorking, !isCovered, !isFaceUp {
            touch = Touch(at: .now, after: isAfterClick ? .clicking : .working)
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
        let isMove = Self.moves.contains(kind)
        guard isMove || Self.touches.contains(kind) else { return false }
        let distance = isMove ? hypot(event.getDoubleValueField(.mouseEventDeltaX), event.getDoubleValueField(.mouseEventDeltaY)) : nil
        if touch?.begins(moving: distance, at: .now) == true { DispatchQueue.main.async { self.tell(.touched) } }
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
        isAfterClick = false
        if touch?.begins(moving: event.type == .mouseMoved ? hypot(event.deltaX, event.deltaY) : nil, at: .now) == true { takeOver() }
    }

    private func takeOver() {
        guard isWorking else { return }
        isWorking = false
        tell(.takeover)
    }
}

private func isOwn(_ event: CGEvent) -> Bool { event.getIntegerValueField(.eventSourceUserData) == OwnInput.mark }
