import CoreGraphics
import ImageIO
import SamanthaCore
import ScreenCaptureKit
import UniformTypeIdentifiers

/// Pictures of the screen for an AI. Password managers and Samantha herself are never in them.
public enum ScreenCapture {
    public struct Picture: Sendable { public let jpeg: Data, map: ScreenMap }

    static let passwordManagers: Set<String> = [
        "com.apple.Passwords", "com.apple.keychainaccess", "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop",
        "com.dashlane.dashlanephonefinal", "com.dashlane.Dashlane", "com.lastpass.LastPass", "com.lastpass.lastpassmacdesktop", "org.keepassxc.keepassxc",
        "com.callpod.keepermac.lite", "in.sinew.Enpass-Desktop", "com.nordpass.macos.NordPass", "me.proton.pass.electron", "com.markmcguill.strongbox.mac",
        "com.roboform.roboform-mac",
    ]

    public static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }
    /// macOS shows its own question the first time, and does nothing later.
    public static func askForPermission() { _ = CGRequestScreenCaptureAccess() }

    /// Also its parts, such as `com.apple.Passwords.MenuBarExtra`.
    static func belongs(_ bundle: String, to app: String) -> Bool { bundle == app || bundle.hasPrefix(app + ".") }

    /// The display that shows most of `area`, without the windows of the apps in `hidden`.
    static func take(showing area: CGRect, hidden: Set<String> = []) async throws -> Picture {
        guard isAllowed else { throw Problem("I need Screen Recording in System Settings before I can look at the screen.") }
        guard let display = await Desktop.display(showing: area) else { throw Problem("I can't find a display.") }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let source = content.displays.first(where: { $0.displayID == display.id }) else { throw Problem("I can't find a display.") }
        let secret = passwordManagers.union(hidden)
        let left = content.applications.filter { app in app.processID == getpid() || secret.contains { Self.belongs(app.bundleIdentifier, to: $0) } }
        let map = ScreenMap(display: display.id, area: display.frame, scale: display.scale)
        let how = SCStreamConfiguration()
        (how.width, how.height, how.showsCursor, how.captureResolution) = (map.width, map.height, false, .best)
        let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: source, excludingApplications: left, exceptingWindows: []), configuration: how)
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { throw Problem("The picture couldn't be made.") }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw Problem("The picture couldn't be made.") }
        return Picture(jpeg: data as Data, map: map)
    }
}
