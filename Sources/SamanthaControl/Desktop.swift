import AppKit
import SamanthaCore

/// An app that is running.
struct App: Sendable, Equatable {
    let pid: pid_t
    /// The name of its file, which is the same in every language: "Notes", not "Notas".
    let name: String
    let bundle: String
    let isBrowser: Bool
    /// Shows its controls only after being asked.
    let isChromium: Bool, isElectron: Bool

    var element: AXElement { .app(pid) }
    var isSamantha: Bool { pid == getpid() }
}

/// Apps, windows and displays, as macOS lists them. Positions start at the top left of the main display.
@MainActor
enum Desktop {
    // MARK: - Apps

    private static var known: [pid_t: App] = [:]
    private static let browsers: Set<String> = {
        let apps = NSWorkspace.shared.urlsForApplications(toOpen: URL(string: "https://example.com")!)
        return Set(apps.compactMap { Bundle(url: $0)?.bundleIdentifier })
    }()

    static func app(_ running: NSRunningApplication) -> App {
        let pid = running.processIdentifier, bundle = running.bundleIdentifier ?? ""
        if let app = known[pid], app.bundle == bundle { return app }
        let parts = running.bundleURL.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.appending(path: "Contents/Frameworks").path) } ?? []
        let isBrowser = browsers.contains(bundle)
        let app = App(
            pid: pid, name: running.bundleURL?.deletingPathExtension().lastPathComponent ?? running.localizedName ?? "", bundle: bundle, isBrowser: isBrowser,
            isChromium: isBrowser && parts.contains { $0.hasSuffix(" Framework.framework") }, isElectron: parts.contains("Electron Framework.framework"))
        known[pid] = app
        return app
    }

    static func app(_ pid: pid_t) -> App? { NSRunningApplication(processIdentifier: pid).map(app) }
    static var front: App? { NSWorkspace.shared.frontmostApplication.map(app) }

    static func running(named name: String) -> App? {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.map(app)
        return NamedApp.match(name, in: apps.map(\.name)).flatMap { name in apps.first { $0.name == name } }
    }

    static func running(where fits: (String) -> Bool) -> [App] {
        NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier.map(fits) ?? false }.map(app)
    }

    private static var found: (apps: [String: URL], at: ContinuousClock.Instant)?

    /// Every app that can be opened by name, under its file name and the name the user sees.
    static var installed: [String: URL] {
        if let found, .now - found.at < .seconds(60) { return found.apps }
        var apps = ["Finder": URL(filePath: "/System/Library/CoreServices/Finder.app")]
        var folders = ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"].map { URL(filePath: $0, directoryHint: .isDirectory) }
        folders.append(URL(filePath: "/System/Cryptexes/App/System/Applications", directoryHint: .isDirectory))
        while let folder = folders.popLast() {
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
            for item in items where (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true || item.pathExtension == "app" {
                if item.pathExtension == "app" {
                    apps[item.deletingPathExtension().lastPathComponent] = item
                    let shown = FileManager.default.displayName(atPath: item.path)
                    apps[shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown] = item
                } else if item.pathComponents.count <= folder.pathComponents.count + 1, folder.pathComponents.count <= 4 {
                    // "Utilities", and the folders that some makers use.
                    folders.append(item)
                }
            }
        }
        found = (apps, .now)
        return apps
    }

    static func open(_ opening: Opening) async throws(Problem) {
        let how = NSWorkspace.OpenConfiguration()
        how.activates = true
        do {
            switch opening {
            case .app(let name):
                guard let url = installed[name] else { throw Problem("I can't find “\(name)”.") }
                _ = try await NSWorkspace.shared.openApplication(at: url, configuration: how)
            case .folder(let url), .document(let url), .website(let url), .program(let url), .link(let url):
                _ = try await NSWorkspace.shared.open(url, configuration: how)
            }
        } catch {
            throw error as? Problem ?? Problem("It couldn't be opened.")
        }
    }

    /// Waits until the app is in front.
    static func bringForward(_ app: App) async -> Bool {
        guard let running = NSRunningApplication(processIdentifier: app.pid) else { return false }
        if running.isHidden { running.unhide() }
        for attempt in 0..<40 {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid { return true }
            // macOS may ignore the polite way. Setting it through accessibility works from the background.
            if attempt % 10 == 0 { running.activate(); app.element.set(kAXFrontmostAttribute, kCFBooleanTrue) }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return false
    }

    // MARK: - Positions

    private static var mainHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
    private static func flipped(_ rect: CGRect) -> CGRect { CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height) }

    static var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    /// The app whose window a click at this point would reach. Windows that let clicks through don't count.
    static func owner(at point: CGPoint) -> pid_t? {
        let number = NSWindow.windowNumber(at: CGPoint(x: point.x, y: mainHeight - point.y), belowWindowWithWindowNumber: 0)
        guard number > 0, let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(number)) as? [[String: Any]] else { return nil }
        return list.first?[kCGWindowOwnerPID as String] as? pid_t
    }

    struct Display: Sendable { let id: CGDirectDisplayID, frame: CGRect, usable: CGRect, scale: CGFloat }

    /// The display that shows most of `area`.
    static func display(showing area: CGRect) -> Display? {
        let screens = NSScreen.screens.map { screen in
            Display(
                id: screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0, frame: flipped(screen.frame),
                usable: flipped(screen.visibleFrame), scale: screen.backingScaleFactor)
        }
        func shared(_ display: Display) -> CGFloat {
            let part = display.frame.intersection(area)
            return part.isNull ? 0 : max(part.width, 1) * max(part.height, 1)
        }
        return screens.max { shared($0) < shared($1) }
    }
}
