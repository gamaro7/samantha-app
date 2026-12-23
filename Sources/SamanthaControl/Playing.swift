import Foundation
import IOKit.pwr_mgt

public enum Playing {
    private static let kinds: Set<String> = [kIOPMAssertionTypePreventUserIdleDisplaySleep, kIOPMAssertionTypeNoDisplaySleep]

    public static func apps() -> Set<pid_t> {
        var found: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&found) == kIOReturnSuccess, let all = found?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
        return Set(all.filter { _, held in held.contains { kinds.contains($0[kIOPMAssertionTypeKey] as? String ?? "") } }.keys.map(\.int32Value)).subtracting([getpid()])
    }
}
