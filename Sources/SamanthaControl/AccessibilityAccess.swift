import ApplicationServices
import Foundation

public enum AccessibilityAccess {
    public static var isAllowed: Bool { check(asking: false) }

    public static func ask() { _ = check(asking: true) }

    public static let name = name(on: ProcessInfo.processInfo.operatingSystemVersion)

    package static func name(on system: OperatingSystemVersion) -> String {
        switch (system.majorVersion, system.minorVersion) {
        case (..<27, _): "Accessibility"
        case (27, ..<3): "Device Control and Data Access"
        default: "System & App Protection Override"
        }
    }

    private static let everyApp: [String: String] = {
        guard let key = constant("kAXTrustedCheckOptionTargetBundleIdentifier"), let value = constant("kAXTrustedCheckTargetAllApplications") else { return [:] }
        return [key: value]
    }()

    private static func constant(_ name: String) -> String? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name)?.assumingMemoryBound(to: Unmanaged<CFString>?.self).pointee?.takeUnretainedValue() as String?
    }

    private static func check(asking: Bool) -> Bool {
        var options: [String: Any] = everyApp
        options["AXTrustedCheckOptionPrompt"] = asking
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}
