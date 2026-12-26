import AppKit
import SamanthaControl
import SamanthaCore
import SamanthaSpeech
import SamanthaUpdate

@MainActor
public enum SamanthaApp {
    private static var delegate: AppDelegate?

    public static func run() -> Never { run(hearing: nil) { _ in } }

    package static func run(
        hearing: AsyncStream<AudioEngine.Frame>?, isLocked: @escaping @MainActor () -> Bool = { ScreenLock.isLocked }, _ started: @escaping (AppModel) -> Void
    ) -> Never {
        let app = NSApplication.shared
        delegate = AppDelegate(hearing, isLocked, started)
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        exit(0)
    }

    package static func quit() { RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } } }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var parts: [AnyObject] = []
    private var setup: SetupWindow?
    private var settings: SettingsWindow?
    private var history: HistoryWindow?
    private let hearing: AsyncStream<AudioEngine.Frame>?, isLocked: @MainActor () -> Bool, started: (AppModel) -> Void

    init(_ hearing: AsyncStream<AudioEngine.Frame>?, _ isLocked: @escaping @MainActor () -> Bool, _ started: @escaping (AppModel) -> Void) {
        (self.hearing, self.isLocked, self.started) = (hearing, isLocked, started)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let own = OwnData(folder: Samantha.folder)
        guard let resources = Bundle.main.resourceURL,
            let store = try? ProfileStore(
                builtIn: resources.appending(path: "Profiles"), own: own.profiles)
        else {
            let alert = NSAlert()
            alert.messageText = "Samantha is missing some of its files"
            alert.informativeText = "Download the app again and replace this copy."
            alert.runModal()
            return NSApp.terminate(nil)
        }
        let model = AppModel(store, Preferences(), own: own, hearing: hearing, isLocked: isLocked)
        self.model = model
        let settings = SettingsWindow(model)
        self.settings = settings
        history = HistoryWindow(model)
        NSApp.mainMenu = Self.mainMenu(settings)
        parts = [MenuBarItem(model), PillWindow(model)]
        Task { if await Updater.finishLast(at: Bundle.main.bundleURL, version: Updates.current) { model.tellUpdated() } }
        for changed in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(forName: .init(changed), object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { model.recheckLock() }
            }
        }
        for returned in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: returned, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { model.recheckLock() }
            }
        }
        if SetupWindow.isDone {
            model.start()
        } else {
            let setup = SetupWindow(model)
            self.setup = setup
            model.openSetup = { setup.show() }
            setup.show()
        }
        started(model)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.needsTimeToQuit else { return .terminateNow }
        Task { sender.reply(toApplicationShouldTerminate: await model.quit()) }
        return .terminateLater
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !SetupWindow.isDone {
            setup?.show()
        } else {
            settings?.show(nil)
        }
        return false
    }

    private static func mainMenu(_ settings: SettingsWindow) -> NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let menu = NSMenu(title: title), holder = NSMenuItem()
            items.forEach(menu.addItem)
            holder.submenu = menu
            bar.addItem(holder)
            return menu
        }
        func item(_ title: String, _ action: Selector, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            return item
        }
        _ = add("Samantha", [
            item("About Samantha", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), .separator(),
            MenuAction("Settings…", key: ",") { settings.show(nil) }, .separator(),
            item("Hide Samantha", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:)), ""), .separator(),
            item("Quit Samantha", #selector(NSApplication.terminate(_:)), "q"),
        ])
        _ = add("Edit", [
            item("Undo", Selector(("undo:")), "z"), item("Redo", Selector(("redo:")), "z", [.command, .shift]), .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"), item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"), item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        NSApp.windowsMenu = add("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), item("Close", #selector(NSWindow.performClose(_:)), "w"),
        ])
        NSApp.helpMenu = add("Help", [MenuAction("Samantha Help", key: "?") { settings.show(.help) }])
        return bar
    }
}

@MainActor
func follow(_ apply: @escaping @MainActor () -> Void) {
    withObservationTracking(apply) { Task { @MainActor in follow(apply) } }
}
