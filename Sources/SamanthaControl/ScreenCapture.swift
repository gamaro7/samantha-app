import CoreGraphics
import ImageIO
import SamanthaCore
import ScreenCaptureKit
import UniformTypeIdentifiers

public enum ScreenCapture {
    struct Picture: Sendable { let jpeg: Data, map: ScreenMap }

    public static let passwordManagerApps: [(name: String, bundles: [String])] = [
        ("Passwords", ["com.apple.Passwords"]), ("Keychain Access", ["com.apple.keychainaccess"]),
        ("1Password", ["com.1password.1password", "com.agilebits.onepassword7"]), ("Bitwarden", ["com.bitwarden.desktop"]),
        ("Dashlane", ["com.dashlane.dashlanephonefinal", "com.dashlane.Dashlane"]), ("LastPass", ["com.lastpass.LastPass", "com.lastpass.lastpassmacdesktop"]),
        ("KeePassXC", ["org.keepassxc.keepassxc"]), ("Keeper", ["com.callpod.keepermac.lite"]), ("Enpass", ["in.sinew.Enpass-Desktop"]),
        ("NordPass", ["com.nordpass.macos.NordPass"]), ("Proton Pass", ["me.proton.pass.electron"]), ("Strongbox", ["com.markmcguill.strongbox.mac"]),
        ("RoboForm", ["com.roboform.roboform-mac"]),
    ]
    private static let browserBars: CGFloat = 120
    static let passwordManagers = Set(passwordManagerApps.flatMap(\.bundles))

    public static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    public static func picture(hidden: Set<String>, longEdge: Int = 1_280) async throws -> Data {
        try await take(showing: CGDisplayBounds(CGMainDisplayID()), longEdge: longEdge, hidden: hidden).jpeg
    }
    public static func askForPermission() { _ = CGRequestScreenCaptureAccess() }
    private static let notAllowed = Problem("I need Screen Recording in System Settings before I can look at the screen.")

    package static func belongs(_ bundle: String, to app: String) -> Bool { bundle == app || bundle.hasPrefix(app + ".") }

    package static func shade(of app: pid_t, showing area: CGRect, isBrowser: Bool, longEdge: Int = 320) async throws -> Shade {
        guard isAllowed else { throw notAllowed }
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let windows = content.windows.filter { $0.owningApplication?.processID == app && $0.windowLayer == 0 }
        guard let window = windows.first(where: { $0.frame == area }) ?? windows.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else {
            throw Problem("There is no window to look at.")
        }
        let map = ScreenMap(area: window.frame, scale: 1, longEdge: longEdge), how = SCStreamConfiguration()
        (how.width, how.height, how.showsCursor) = (map.width, map.height, false)
        let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: how)
        let bars = isBrowser ? min(Int(browserBars / window.frame.height * CGFloat(map.height)), map.height / 2) : 0
        return try Shade(image.cropping(to: CGRect(x: 0, y: bars, width: map.width, height: map.height - bars)) ?? image)
    }

    static func take(showing area: CGRect, longEdge: Int, hidden: Set<String> = []) async throws -> Picture {
        guard isAllowed else { throw notAllowed }
        guard let display = await Desktop.display(showing: area) else { throw Problem("I can't find a display.") }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let source = content.displays.first(where: { $0.displayID == display.id }) else { throw Problem("I can't find a display.") }
        let secret = passwordManagers.union(hidden)
        let left = content.applications.filter { app in app.processID == getpid() || secret.contains { Self.belongs(app.bundleIdentifier, to: $0) } }
        let map = ScreenMap(area: display.frame, scale: display.scale, longEdge: longEdge)
        let how = SCStreamConfiguration()
        (how.width, how.height, how.showsCursor, how.captureResolution) = (map.width, map.height, false, .best)
        let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: source, excludingApplications: left, exceptingWindows: content.windows.filter { $0.owningApplication?.processID == getpid() && $0.windowLayer == 0 }), configuration: how)
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { throw Problem("The picture couldn't be made.") }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw Problem("The picture couldn't be made.") }
        return Picture(jpeg: data as Data, map: map)
    }
}
