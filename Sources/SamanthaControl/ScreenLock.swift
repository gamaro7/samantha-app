import CoreGraphics
import IOKit.pwr_mgt
import SamanthaCore

public enum ScreenLock {
    private static let modifierKeys: [CGKeyCode] = [55, 54, 59, 62, 56, 60, 58, 61]

    public static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true }

    public static func lock() {
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            let shortcut = CGEvent(keyboardEventSource: source, virtualKey: 12, keyDown: isDown)
            shortcut?.flags = [.maskControl, .maskCommand]
            OwnInput.post(shortcut)
        }
        releaseModifiers()
    }

    public static func lockForSure() async {
        while !isLocked, !Task.isCancelled {
            lock()
            for _ in 0..<40 where !isLocked { try? await Task.sleep(for: .milliseconds(50)) }
        }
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
