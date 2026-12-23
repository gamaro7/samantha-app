import AppKit
import SamanthaCore

package enum Backdrop {
    package static func shade(_ accent: String) -> [Double] {
        let bright = Accent(accent)
        return [bright.red, bright.green, bright.blue].map { $0 * 0.55 }
    }

    static func color(_ accent: String) -> NSColor {
        let shade = shade(accent)
        return NSColor(srgbRed: shade[0], green: shade[1], blue: shade[2], alpha: 1)
    }

    @MainActor static var layout: [String] { NSScreen.screens.map { "\($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] ?? 0) \($0.frame)" } }
}

extension NSPanel {
    convenience init(over screen: NSScreen, _ color: NSColor) {
        self.init(floating: screen.frame.size)
        (level, backgroundColor, animationBehavior) = (NSWindow.Level(rawValue: Int(CGShieldingWindowLevel())), color, .none)
        setFrame(screen.frame, display: true)
    }
}
