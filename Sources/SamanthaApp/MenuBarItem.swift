import AppKit
import SamanthaCore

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
        follow { [weak self] in self?.draw(model.status.profile, isMuted: model.isMuted, isAwake: model.status.state != .asleep) }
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
            let look = Ribbon.Look(thin: 0.8, thick: 1, tall: 1.9), reach = Ribbon.reach(look)
            for shape in Ribbon.shapes(at: nil, in: CGRect(x: 1.5 - reach, y: 0, width: 21 + 2 * reach, height: 18), look: look) {
                ink.withAlphaComponent(ink.alphaComponent * shape.level).setFill()
                NSBezierPath(cgPath: shape.path.cgPath).fill()
            }
            if isMuted {
                let strike = NSBezierPath()
                strike.move(to: NSPoint(x: 6, y: 16))
                strike.line(to: NSPoint(x: 18, y: 2))
                ink.setStroke()
                strike.lineWidth = 1.9
                strike.lineCapStyle = .round
                strike.stroke()
            }
            return true
        }
        image.isTemplate = !isFilled
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, key: String = "", in menu: NSMenu = menu, _ act: (() -> Void)? = nil) -> NSMenuItem {
            let item = MenuAction(title, key, act)
            menu.addItem(item)
            return item
        }
        let model = model
        if !SetupWindow.isDone {
            _ = add("Finish setting up…") { model.openSetup() }
            menu.addItem(.separator())
        }
        _ = add(model.doing)
        if model.problem?.stopsHer == true {
            _ = add("Try again") { model.press(.retry) }
        } else if let missing = model.missing {
            _ = add("Allow \(missing.rawValue)…") { missing.ask() }
        } else {
            _ = add(model.microphone)
        }
        menu.addItem(.separator())
        if model.status.state != .asleep { _ = add("Go to sleep") { model.sleep(because: .menu) } }
        _ = add(model.isMuted ? "Unmute" : "Mute", key: "m") { model.setMuted(!model.isMuted) }
        _ = add("Type a request…", key: "t", model.isReady ? { model.shortcut(.type) } : nil)
        let profiles = NSMenu()
        profiles.autoenablesItems = false
        for profile in model.profiles {
            add(profile.name, in: profiles) { model.use(profile.id) }.state = profile.id == model.status.profile.id ? .on : .off
        }
        add("Profile") {}.submenu = profiles
        menu.addItem(.separator())
        _ = add("History…", key: "y") { model.openHistory(.conversations) }
        _ = add("Settings…", key: ",") { model.openSettings(nil) }
        _ = add("Help") { model.openSettings(.help) }
        if case .newer(let version, let page) = model.updates.state { _ = add("Version \(version) is available…") { NSWorkspace.shared.open(page) } }
        _ = add("Quit", key: "q") { NSApp.terminate(nil) }
    }
}

final class MenuAction: NSMenuItem {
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
