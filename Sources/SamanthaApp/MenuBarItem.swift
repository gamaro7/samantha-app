import AppKit
import SamanthaCore

/// Her icon and menu. The icon fills with the profile's colour while she listens, and is struck through when the
/// microphone is off.
@MainActor
final class MenuBarItem: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    init(_ model: AppModel) {
        self.model = model
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        item.button?.imagePosition = .imageOnly
        follow { [weak self] in self?.draw(model.status.profile, isMuted: model.status.isMuted, isAwake: model.status.state != .asleep) }
    }

    private func draw(_ profile: Profile, isMuted: Bool, isAwake: Bool) {
        item.button?.image = Self.icon(Accent(profile.accentColor), isMuted: isMuted, isFilled: isAwake && !isMuted)
        item.button?.setAccessibilityLabel("\(profile.name), \(model.microphone)")
        item.button?.toolTip = "\(profile.name): \(model.microphone)"
    }

    static func icon(_ accent: Accent, isMuted: Bool, isFilled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 24, height: 18), flipped: true) { area in
            var ink = NSColor.black
            if isFilled {
                let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                let shade = isDark ? accent.onDark : accent.onLight
                NSColor(srgbRed: shade.red, green: shade.green, blue: shade.blue, alpha: 1).setFill()
                NSBezierPath(roundedRect: area, xRadius: 5, yRadius: 5).fill()
                ink = isDark ? NSColor(white: 0, alpha: 0.85) : .white
            }
            let wave = NSBezierPath()
            wave.move(to: NSPoint(x: 4.5, y: 9))
            for (i, height) in [-7.0, 7, -7].enumerated() {
                let x = 4.5 + Double(i) * 5
                wave.curve(to: NSPoint(x: x + 5, y: 9), controlPoint1: NSPoint(x: x + 1.7, y: 9 + height), controlPoint2: NSPoint(x: x + 3.3, y: 9 + height))
            }
            if isMuted {
                wave.move(to: NSPoint(x: 6, y: 16))
                wave.line(to: NSPoint(x: 18, y: 2))
            }
            ink.setStroke()
            wave.lineWidth = 1.9
            wave.lineCapStyle = .round
            wave.stroke()
            return true
        }
        // A template takes the menu bar's own colour.
        image.isTemplate = !isFilled
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ key: String = "", in menu: NSMenu = menu, _ act: (() -> Void)? = nil) -> NSMenuItem {
            let item = ActionItem(title, key, act)
            menu.addItem(item)
            return item
        }
        let model = model
        _ = add(model.doing)
        _ = add(model.microphone)
        menu.addItem(.separator())
        _ = add(model.status.isMuted ? "Unmute" : "Mute", "m") { model.setMuted(!model.status.isMuted) }
        _ = add("Type a request…", "t") { model.shortcut(.type) }
        let profiles = NSMenu()
        profiles.autoenablesItems = false
        for profile in model.profiles {
            add(profile.name, in: profiles) { model.use(profile.id) }.state = profile.id == model.status.profile.id ? .on : .off
        }
        add("Profile") {}.submenu = profiles
        menu.addItem(.separator())
        _ = add("Settings…", ",") { model.openSettings(nil) }
        if case .newer(let version, let page) = model.updates.state { _ = add("Version \(version) is available…") { NSWorkspace.shared.open(page) } }
        _ = add("Quit", "q") { NSApp.terminate(nil) }
    }

    private final class ActionItem: NSMenuItem {
        private let act: (() -> Void)?

        init(_ title: String, _ key: String, _ act: (() -> Void)?) {
            self.act = act
            super.init(title: title, action: #selector(run), keyEquivalent: key)
            target = self
            isEnabled = act != nil
        }

        required init(coder: NSCoder) { fatalError("Menus are made in code") }

        @objc private func run() { act?() }
    }
}
