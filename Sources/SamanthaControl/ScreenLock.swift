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
    private static let modifierKeys: [CGKeyCode] = [55, 54, 59, 62, 56, 60, 58, 61]

    public static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true }

    @MainActor
    public static func lock() async throws {
        guard let (code, flags) = Keyboard.current()?.key(shortcut) else { throw Failure.noKey }
        for _ in 0..<tries where !isLocked {
            try Task.checkCancellation()
            let source = CGEventSource(stateID: .hidSystemState)
            for isDown in [true, false] {
                let key = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: isDown)
                key?.flags = flags
                OwnInput.post(key)
            }
            releaseModifiers()
            for _ in 0..<40 where !isLocked { try await Task.sleep(for: .milliseconds(50)) }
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

    static func releaseModifiers() {
        let source = CGEventSource(stateID: .hidSystemState)
        for code in modifierKeys {
            let key = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)
            key?.type = .flagsChanged
            key?.flags = []
            OwnInput.post(key)
        }
    }
}
