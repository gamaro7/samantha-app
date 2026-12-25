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

    public static func picture(hidden: Set<String>, longEdge: Int = 1_280, ringing spot: CGRect? = nil, in color: CGColor = .white) async throws -> Data {
        try await take(showing: spot ?? CGDisplayBounds(CGMainDisplayID()), longEdge: longEdge, hidden: hidden, ring: spot.map { ($0, color) }).jpeg
    }
    public static func askForPermission() { _ = CGRequestScreenCaptureAccess() }
    private static let notMade = Problem("The picture couldn't be made.")
    private static let notAllowed = Problem("I need Screen Recording in System Settings before I can look at the screen.")

    @MainActor static var ownWindows: Set<CGWindowID> {
        Set(NSApplication.shared.windows.filter { $0.level == .normal && $0.canBecomeKey && $0.windowNumber > 0 }.map { CGWindowID($0.windowNumber) })
    }

    static func isSecret(_ bundle: String, _ hidden: Set<String>) -> Bool { passwordManagers.union(hidden).contains { belongs(bundle, to: $0) } }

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
        guard bars > 0, let top = image.cropping(to: CGRect(x: 0, y: 0, width: map.width, height: bars)),
            let page = image.cropping(to: CGRect(x: 0, y: bars, width: map.width, height: map.height - bars))
        else { return try Shade(image) }
        return try Shade(page: page, bars: top, on: map)
    }

    static func ringLine(around spot: CGRect, on map: ScreenMap) -> CGRect { map.pixels(spot).insetBy(dx: -8, dy: -8) }

    static func ringed(_ image: CGImage, around spot: CGRect, on map: ScreenMap, in color: CGColor) throws -> CGImage {
        guard let context = CGContext(
            data: nil, width: map.width, height: map.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw notMade }
        context.draw(image, in: CGRect(x: 0, y: 0, width: map.width, height: map.height))
        context.translateBy(x: 0, y: CGFloat(map.height))
        context.scaleBy(x: 1, y: -1)
        let line = ringLine(around: spot, on: map), round = min(10, line.width / 2, line.height / 2)
        for (width, shade) in [(10, CGColor.white), (6, color)] as [(CGFloat, CGColor)] {
            context.addPath(CGPath(roundedRect: line, cornerWidth: round, cornerHeight: round, transform: nil))
            context.setLineWidth(width)
            context.setStrokeColor(shade)
            context.strokePath()
        }
        guard let ringed = context.makeImage() else { throw notMade }
        return ringed
    }

    static func take(showing area: CGRect, longEdge: Int, hidden: Set<String> = [], ring: (spot: CGRect, color: CGColor)? = nil) async throws -> Picture {
        guard isAllowed else { throw notAllowed }
        guard let display = await Desktop.display(showing: area) else { throw Problem("I can't find a display.") }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let source = content.displays.first(where: { $0.displayID == display.id }) else { throw Problem("I can't find a display.") }
        let own = await ownWindows, left = content.applications.filter { $0.processID == getpid() || isSecret($0.bundleIdentifier, hidden) }
        let map = ScreenMap.picture(of: display.frame, scale: display.scale, longEdge: longEdge)
        let how = SCStreamConfiguration()
        (how.width, how.height, how.showsCursor, how.captureResolution) = (map.width, map.height, false, .best)
        let screen = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: source, excludingApplications: left, exceptingWindows: content.windows.filter { own.contains($0.windowID) }), configuration: how)
        let image = try ring.map { try ringed(screen, around: $0.spot, on: map, in: $0.color) } ?? screen, data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { throw notMade }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw notMade }
        return Picture(jpeg: data as Data, map: map)
    }
}
