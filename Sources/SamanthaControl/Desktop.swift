import AppKit
import SamanthaCore
import Synchronization

struct App: Sendable, Equatable {
    let pid: pid_t
    let name: String
    let bundle: String
    let isBrowser: Bool
    let engine: Engine?

    enum Engine { case chromium, electron, gecko }

    var element: AXElement { .app(pid) }
    var isSamantha: Bool { pid == getpid() }
}

@MainActor
enum Desktop {
    private static var known: [pid_t: App] = [:]
    private static let anyPage = URL(string: "https://example.com")!
    private static let browserApps = NSWorkspace.shared.urlsForApplications(toOpen: anyPage)
    private static let browsers = Set(browserApps.compactMap { Bundle(url: $0)?.bundleIdentifier })

    static func browser(for said: String, front: App) -> URL? {
        let named = NamedApp.mentioned(in: said, among: browserApps.map { $0.deletingPathExtension().lastPathComponent })
        if let named { return browserApps.first { $0.deletingPathExtension().lastPathComponent == named } }
        return front.isBrowser ? NSRunningApplication(processIdentifier: front.pid)?.bundleURL : nil
    }

    static func running(browser: URL?) -> App? {
        let browser = browser ?? NSWorkspace.shared.urlForApplication(toOpen: anyPage)
        guard let bundle = browser.flatMap({ Bundle(url: $0)?.bundleIdentifier }) else { return nil }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        return (running.first(where: \.isActive) ?? running.first).map(app)
    }

    static func isOpening(_ app: App) -> Bool {
        NSRunningApplication(processIdentifier: app.pid)?.launchDate.map { $0.timeIntervalSinceNow > -5 } ?? false
    }

    static func app(_ running: NSRunningApplication) -> App {
        let pid = running.processIdentifier, bundle = running.bundleIdentifier ?? ""
        if let app = known[pid], app.bundle == bundle { return app }
        let parts = running.bundleURL.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.appending(path: "Contents/Frameworks").path) } ?? []
        let isBrowser = browsers.contains(bundle)
        let app = App(
            pid: pid, name: running.bundleURL?.deletingPathExtension().lastPathComponent ?? running.localizedName ?? "", bundle: bundle, isBrowser: isBrowser,
            engine: engine(parts, isBrowser: isBrowser, isGecko: running.bundleURL.map { FileManager.default.fileExists(atPath: $0.appending(path: "Contents/MacOS/XUL").path) } == true))
        known[pid] = app
        return app
    }

    nonisolated static func engine(_ frameworks: [String], isBrowser: Bool, isGecko: Bool = false) -> App.Engine? {
        if isGecko { return .gecko }
        if frameworks.contains("Electron Framework.framework") { return .electron }
        return frameworks.contains("Chromium Embedded Framework.framework") || isBrowser && frameworks.contains { $0.hasSuffix(" Framework.framework") } ? .chromium : nil
    }

    private nonisolated static let promptPrograms: Set<String> = [
        "UserNotificationCenter", "SecurityAgent", "authorizationhost", "coreautha", "LocalAuthenticationRemoteService", "universalAccessAuthWarn", "CoreServicesUIAgent",
    ]

    nonisolated static func isMacPrompt(program path: String) -> Bool { path.hasPrefix("/System/Library/") && promptPrograms.contains((path as NSString).lastPathComponent) }

    nonisolated static func isMacPrompt(_ pid: pid_t) -> Bool {
        var path = [UInt8](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &path, UInt32(path.count))
        return length > 0 && isMacPrompt(program: String(decoding: path.prefix(Int(length)), as: UTF8.self))
    }

    nonisolated static var isMacAsking: Bool { Set(ShownWindow.Listed.all().map(\.pid)).contains(where: isMacPrompt) }

    static func app(_ pid: pid_t) -> App? { NSRunningApplication(processIdentifier: pid).map(app) }
    static var front: App? { NSWorkspace.shared.frontmostApplication.map(app) }

    static func running(named name: String) -> App? {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.map(app)
        return NamedApp.match(name, in: apps.map(\.name)).flatMap { name in apps.first { $0.name == name } }
    }

    static func running(where fits: (String) -> Bool) -> [App] {
        NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier.map(fits) ?? false }.map(app)
    }

    private nonisolated static let found = Mutex<(apps: [String: URL], at: ContinuousClock.Instant)?>(nil)

    @concurrent static func installed() async -> [String: URL] {
        if let found = found.withLock({ $0 }), .now - found.at < .seconds(60) { return found.apps }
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
        found.withLock { [apps] in $0 = (apps, .now) }
        return apps
    }

    private static let missionControl = URL(filePath: "/System/Applications/Mission Control.app")
    private static let missionControlLayers: Set<Int> = [0, 18]
    private static let missionControlClosingTime = Duration.milliseconds(400)

    static func showsMissionControl(_ windows: [[String: Any]], dock: pid_t?, displays: [CGRect]) -> Bool {
        guard let dock else { return false }
        let covering = windows.compactMap { window -> (layer: Int, frame: CGRect)? in
            guard window[kCGWindowOwnerPID as String] as? pid_t == dock, let layer = window[kCGWindowLayer as String] as? Int,
                let bounds = window[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return (layer, frame)
        }
        return displays.contains { display in missionControlLayers.allSatisfy { layer in covering.contains { $0 == (layer, display) } } }
    }

    static func isMissionControl(_ opening: Opening, among apps: [String: URL]) -> Bool {
        guard case .app(let name) = opening, let app = apps[name] else { return false }
        func place(_ url: URL) -> String { url.standardizedFileURL.resolvingSymlinksInPath().path }
        return place(app) == place(missionControl)
    }

    private static var isMissionControlShown: Bool {
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return showsMissionControl(windows, dock: dock, displays: displays.map(\.frame))
    }

    private static func isMissionControlUp(longerThan time: Duration) async -> Bool {
        let end = ContinuousClock.now + time
        repeat {
            guard isMissionControlShown else { return false }
            try? await Task.sleep(for: .milliseconds(25))
        } while .now < end
        return true
    }

    private static func leaveMissionControl() async {
        guard await isMissionControlUp(longerThan: missionControlClosingTime) else { return }
        let how = NSWorkspace.OpenConfiguration()
        how.activates = false
        _ = try? await NSWorkspace.shared.openApplication(at: missionControl, configuration: how)
        let end = ContinuousClock.now + .milliseconds(1_500)
        var goneFor = 0
        while goneFor < 3, .now < end {
            try? await Task.sleep(for: .milliseconds(25))
            goneFor = isMissionControlShown ? 0 : goneFor + 1
        }
    }

    static func open(_ opening: Opening, in browser: URL? = nil) async throws(Problem) {
        let installed = await installed()
        if !isMissionControl(opening, among: installed) { await leaveMissionControl() }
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
        await leaveMissionControl()
        if running.isHidden { running.unhide() }
        return await FrontApp.becomes(app.pid) { running.activate(); app.element.set(kAXFrontmostAttribute, kCFBooleanTrue) }
    }

    private static var mainHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
    private static func flipped(_ rect: CGRect) -> CGRect { CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height) }

    static var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    static func pointer(over app: App) -> CGPoint? {
        let point = pointer, hers = (NSApp?.windows ?? []).contains { $0.isVisible && $0.level > .normal && !$0.ignoresMouseEvents && flipped($0.frame).contains(point) }
        return !hers && owner(at: point) == app.pid ? point : nil
    }

    static func owner(at point: CGPoint) -> pid_t? {
        var above = 0
        while true {
            let number = NSWindow.windowNumber(at: CGPoint(x: point.x, y: mainHeight - point.y), belowWindowWithWindowNumber: above)
            guard number > 0, let window = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(number)) as? [[String: Any]])?.first,
                let pid = window[kCGWindowOwnerPID as String] as? pid_t
            else { return nil }
            guard pid == getpid(), window[kCGWindowLayer as String] as? Int ?? 0 != 0 else { return pid }
            above = number
        }
    }

    @MainActor static func letHerClicksThrough() async -> [NSWindow] {
        let panels = (NSApp?.windows ?? []).filter { $0.isVisible && $0.level > .normal && !$0.ignoresMouseEvents }
        await set(panels, ignoring: true)
        return panels
    }

    @MainActor static func catchClicksAgain(_ panels: [NSWindow]) async {
        await set(panels, ignoring: false)
    }

    @MainActor private static func set(_ panels: [NSWindow], ignoring: Bool) async {
        for panel in panels { panel.ignoresMouseEvents = ignoring }
        func isHit(_ panel: NSWindow) -> Bool { NSWindow.windowNumber(at: NSPoint(x: panel.frame.midX, y: panel.frame.midY), belowWindowWithWindowNumber: 0) == panel.windowNumber }
        for _ in 0..<50 where panels.contains(where: { isHit($0) == $0.ignoresMouseEvents }) { try? await Task.sleep(for: .milliseconds(2)) }
    }

    struct Display: Sendable { let id: CGDirectDisplayID, frame: CGRect, usable: CGRect, scale: CGFloat }

    private static var displays: [Display] {
        NSScreen.screens.map { screen in
            Display(
                id: screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0, frame: flipped(screen.frame),
                usable: flipped(screen.visibleFrame), scale: screen.backingScaleFactor)
        }
    }

    static func display(showing area: CGRect) -> Display? {
        func shared(_ display: Display) -> CGFloat {
            let part = display.frame.intersection(area)
            return part.isNull ? 0 : max(part.width, 1) * max(part.height, 1)
        }
        return displays.max { shared($0) < shared($1) }
    }
}
