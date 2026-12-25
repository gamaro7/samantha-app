import CoreGraphics
import Foundation
import IOKit.pwr_mgt
import SamanthaCore

public enum ScreenLock {
    public enum Failure: LocalizedError {
        case noKey, refused

        public var errorDescription: String? {
            switch self {
            case .noKey: "This keyboard has no Q for ⌃⌘Q, which locks this Mac."
            case .refused: "This Mac didn’t lock with ⌃⌘Q after \(ScreenLock.tries) tries."
            }
        }
    }

    static let shortcut = KeyCombo([.ctrl, .cmd], "q"), tries = 10
    public static let pause = Duration.seconds(5)

    public static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true }

    @MainActor
    @discardableResult
    package static func key() throws -> (CGKeyCode, CGEventFlags) {
        guard let key = Keyboard.current()?.key(shortcut) else { throw Failure.noKey }
        return key
    }

    @MainActor
    public static func lock() async throws {
        let (code, flags) = try key()
        for _ in 0..<tries where !isLocked {
            try Task.checkCancellation()
            let source = CGEventSource(stateID: .hidSystemState)
            for isDown in [true, false] {
                let key = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: isDown)
                key?.flags = flags
                OwnInput.post(key)
            }
            Modifiers.release(flags)
            for _ in 0..<40 where !isLocked { try? await Task.sleep(for: .milliseconds(50)) }
        }
        guard isLocked else { throw Failure.refused }
    }

    static func wake() async {
        let isAsleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        var activity = IOPMAssertionID(0)
        IOPMAssertionDeclareUserActivity("Unlocking" as CFString, kIOPMUserActiveLocal, &activity)
        try? await Task.sleep(for: .milliseconds(isAsleep ? 1_500 : 300))
    }

    static func opens(within limit: Duration) async -> Bool {
        let end = ContinuousClock.now + limit
        while isLocked, .now < end { try? await Task.sleep(for: .milliseconds(20)) }
        return !isLocked
    }
}
