import AppKit

@MainActor
final class Tube: NSObject, NSApplicationDelegate {
    private let log: FixtureLog
    private var window: NSWindow!
    private var tube: TubePage!

    init(log: FixtureLog) { self.log = log }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 860), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
            defer: false)
        (window.title, window.isReleasedWhenClosed) = ("YouTube", false)
        tube = TubePage(in: window)
        tube.note = { [log] in log.note($0) }
        tube.opened = { [weak self] in self?.window.makeKeyAndOrderFront(nil) }
        NSApp.mainMenu = menu
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(told), name: .init("samantha.fixture"), object: nil, suspensionBehavior: .deliverImmediately)
        log.note("ready")
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        tube.go(to: url)
    }

    func applicationShouldHandleReopen(_ application: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil)
        return true
    }

    @objc private func told(_ order: Notification) { tube.told(order.object as? String ?? "") }

    @objc private func openLocation() {
        window.makeFirstResponder(tube.address)
        tube.address.currentEditor()?.selectAll(nil)
    }

    @objc private func back() { tube.page.goBack() }
    @objc private func forward() { tube.page.goForward() }

    private var menu: NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let menu = NSMenu(title: title), item = NSMenuItem()
            for (title, action, key) in items { menu.addItem(withTitle: title, action: action, keyEquivalent: key) }
            item.submenu = menu
            bar.addItem(item)
        }
        add("FixtureBrowser", [("Quit", #selector(NSApplication.terminate(_:)), "q")])
        add("File", [("Open Location", #selector(openLocation), "l")])
        add(
            "Edit",
            [
                ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"),
                ("Select All", #selector(NSText.selectAll(_:)), "a"),
            ])
        add("History", [("Back", #selector(back), "["), ("Forward", #selector(forward), "]")])
        return bar
    }
}
