import AppKit
import SamanthaCore

/// The app, apart from its one-line `main.swift`, so the bench can draw the interface too.
@MainActor
public enum SamanthaApp {
    private static var delegate: AppDelegate?

    public static func run() -> Never {
        let app = NSApplication.shared
        delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        exit(0)
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var parts: [AnyObject] = []
    private var setup: SetupWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let resources = Bundle.main.resourceURL,
            let store = try? ProfileStore(
                builtIn: resources.appending(path: "Profiles"), own: OwnData.profiles)
        else {
            let alert = NSAlert()
            alert.messageText = "Samantha is missing some of her files"
            alert.informativeText = "Download the app again and replace this copy."
            alert.runModal()
            return NSApp.terminate(nil)
        }
        let model = AppModel(store)
        self.model = model
        NSApp.mainMenu = Self.editMenu
        parts = [MenuBarItem(model), PillWindow(model), SettingsWindow(model)]
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.screenLocked() }
        }
        if SetupWindow.isDone {
            model.start()
        } else {
            let setup = SetupWindow(model)
            self.setup = setup
            setup.show()
        }
    }

    /// Opening the app again is the same as tapping the shortcut.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if SetupWindow.isDone { model?.talk() } else { setup?.show() }
        return false
    }

    /// Never seen, but without it Cmd+V does nothing while typing, and Cmd+W nothing in Settings.
    private static var editMenu: NSMenu {
        let menu = NSMenu(), item = NSMenuItem(), edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        for (title, action, key) in [
            ("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
            ("Paste", #selector(NSText.paste), "v"), ("Select All", #selector(NSText.selectAll), "a"),
        ] { edit.addItem(withTitle: title, action: action, keyEquivalent: key) }
        item.submenu = edit
        menu.addItem(item)
        return menu
    }
}

/// Runs `apply` now, and again each time something it read has changed.
@MainActor
func follow(_ apply: @escaping @MainActor () -> Void) {
    withObservationTracking(apply) { Task { @MainActor in follow(apply) } }
}
