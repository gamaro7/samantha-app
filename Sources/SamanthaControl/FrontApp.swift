import AppKit

@MainActor
public enum FrontApp {
    static func becomes(_ pid: pid_t, asking: () -> Void) async -> Bool {
        await waits(until: { isInFront(pid) }, asking)
    }

    @discardableResult
    public static func becomesSamantha(asking: () -> Void = {}) async -> Bool {
        await waits(until: { isInFront(getpid()) && NSApp.keyWindow != nil }, asking)
    }

    private static func isInFront(_ pid: pid_t) -> Bool { NSWorkspace.shared.frontmostApplication?.processIdentifier == pid }

    private static func waits(until isReady: () -> Bool, _ asking: () -> Void) async -> Bool {
        for attempt in 0..<40 {
            if isReady() { return true }
            if attempt % 10 == 0 { asking() }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return false
    }
}
