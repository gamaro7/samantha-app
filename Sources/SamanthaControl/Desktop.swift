import AppKit
import SamanthaCore

struct App: Sendable, Equatable {
    let pid: pid_t
    let name: String
    let bundle: String
    let isBrowser: Bool
    let isChromium: Bool, isElectron: Bool

    var element: AXElement { .app(pid) }
    var isSamantha: Bool { pid == getpid() }
}

@MainActor
enum Desktop {
    private static var known: [pid_t: App] = [:]
    private static let browserApps = NSWorkspace.shared.urlsForApplications(toOpen: URL(string: "https://example.com")!)
    private static let browsers = Set(browserApps.compactMap { Bundle(url: $0)?.bundleIdentifier })

    static func browser(for said: String, front: App) -> URL? {
        let named = NamedApp.mentioned(in: said, among: browserApps.map { $0.deletingPathExtension().lastPathComponent })
        if let named { return browserApps.first { $0.deletingPathExtension().lastPathComponent == named } }
        return front.isBrowser ? NSRunningApplication(processIdentifier: front.pid)?.bundleURL : nil
    }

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

    static var installed: [String: URL] {
        if let found, .now - found.at < .seconds(60) { return found.apps }
        var apps = ["Finder": Opening.finder]
        var folders = Opening.appFolders
        while let folder = folders.popLast() {
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
            for item in items where (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true || item.pathExtension == "app" {
                if item.pathExtension == "app" {
                    apps[item.deletingPathExtension().lastPathComponent] = item
                    let shown = FileManager.default.displayName(atPath: item.path)
                    apps[shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown] = item
                } else if item.pathComponents.count <= folder.pathComponents.count + 1, folder.pathComponents.count <= 4 {
                    folders.append(item)
                }
            }
        }
        found = (apps, .now)
        return apps
    }

    static func open(_ opening: Opening, in browser: URL? = nil) async throws(Problem) {
        let how = NSWorkspace.OpenConfiguration()
        how.activates = true
        do {
            switch opening {
            case .app(let name):
                guard let url = installed[name] else { throw Problem("I can't find “\(name)”.") }
                _ = try await NSWorkspace.shared.openApplication(at: url, configuration: how)
            case .website(let url):
                if let browser {
                    _ = try await NSWorkspace.shared.open([url], withApplicationAt: browser, configuration: how)
                } else {
                    _ = try await NSWorkspace.shared.open(url, configuration: how)
                }
            case .folder(let url), .document(let url), .program(let url), .link(let url):
                _ = try await NSWorkspace.shared.open(url, configuration: how)
            }
        } catch {
            throw error as? Problem ?? Problem("It couldn't be opened.")
        }
    }

    static func bringForward(_ app: App) async -> Bool {
        guard let running = NSRunningApplication(processIdentifier: app.pid) else { return false }
        if running.isHidden { running.unhide() }
        for attempt in 0..<40 {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid { return true }
            if attempt % 10 == 0 { running.activate(); app.element.set(kAXFrontmostAttribute, kCFBooleanTrue) }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return false
    }

    private static var mainHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
    private static func flipped(_ rect: CGRect) -> CGRect { CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height) }

    static var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    static func owner(at point: CGPoint) -> (pid: pid_t, layer: Int)? {
        let number = NSWindow.windowNumber(at: CGPoint(x: point.x, y: mainHeight - point.y), belowWindowWithWindowNumber: 0)
        guard number > 0, let window = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(number)) as? [[String: Any]])?.first,
            let pid = window[kCGWindowOwnerPID as String] as? pid_t
        else { return nil }
        return (pid, window[kCGWindowLayer as String] as? Int ?? 0)
    }

    struct Display: Sendable { let id: CGDirectDisplayID, frame: CGRect, usable: CGRect, scale: CGFloat }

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
