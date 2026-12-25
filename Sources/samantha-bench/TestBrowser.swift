import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
struct TestBrowser {
    let name: String, app: NSRunningApplication, isAlone: Bool
    private let profile: BrowserProfile, ours: AXElement?
    private var root: AXElement { .app(app.processIdentifier) }

    init(_ name: String, isBeside: Bool = false) async throws {
        let old = Self.running(name)
        if name != "Safari", !isBeside, !old.isEmpty { throw BenchError("your own is open, and pages would open there") }
        let profile = try BrowserProfile(for: name)
        try profile.open(nil, isBeside && !old.isEmpty ? ["--window-position=0,0", "--window-size=2000,1400"] : [])
        var opened: NSRunningApplication?
        for _ in 0..<100 where opened == nil {
            try await Task.sleep(for: .milliseconds(100))
            opened = Self.running(name).first { !old.contains($0) } ?? (name == "Safari" ? Self.running(name).first : nil)
        }
        guard let app = opened else { throw BenchError("it didn't open") }
        for _ in 0..<100 where NSWorkspace.shared.frontmostApplication != app {
            app.activate()
            try await Task.sleep(for: .milliseconds(50))
        }
        if name == "Safari" {
            try await Task.sleep(for: .seconds(2))
            Keys.press(KeyCombo([.cmd], "n"), to: app.processIdentifier)
            try await Task.sleep(for: .milliseconds(900))
        }
        (self.name, self.app, self.profile, isAlone) = (name, app, profile, old.isEmpty)
        ours = name == "Safari" ? Self.window(of: app) : nil
    }

    var tabs: Int { max(Self.window(of: app)?.outsidePages.count { $0.subrole == "AXTabButton" } ?? 0, 1) }
    var looseTabs: Int { Self.window(of: app).map(Self.loose) ?? 0 }
    var page: String? { Self.window(of: app)?.outsidePages.first { $0.role == "AXWebArea" }?.value(kAXURLAttribute).map { "\($0)" } }

    func show(_ link: URL) throws { try profile.open(link.absoluteString) }

    func isShowing(_ words: String) -> Bool { text(with: words) != nil }

    func text(with words: String) -> String? {
        Self.window(of: app)?.firstDescendant { $0.role == kAXStaticTextRole && ($0.value(kAXValueAttribute) as? String)?.contains(words) == true }?.value(kAXValueAttribute) as? String
    }

    func press(_ combo: KeyCombo) async throws {
        guard NSWorkspace.shared.frontmostApplication == app else { throw BenchError("it isn't in front") }
        Keys.press(combo, to: app.processIdentifier)
        try await Task.sleep(for: .milliseconds(900))
    }

    func closeWindow() async throws -> Bool {
        let windows = AXElement.app(app.processIdentifier).elements(kAXWindowsAttribute)
        guard isAlone, windows.allSatisfy({ name != "Safari" || $0 == ours || Self.loose($0) <= 1 }) else { return false }
        for _ in windows { try await press(KeyCombo([.cmd, .shift], "w")) }
        return AXElement.app(app.processIdentifier).elements(kAXWindowsAttribute).isEmpty
    }

    func close() async throws {
        while let ours, Self.window(of: app) == ours { try await press(KeyCombo([.cmd], "w")) }
        if name != "Safari" || isAlone { app.terminate() }
        for _ in 0..<50 where !app.isTerminated && (name != "Safari" || isAlone) { try await Task.sleep(for: .milliseconds(100)) }
        if name != "Safari", !app.isTerminated { app.forceTerminate() }
        profile.remove()
    }

    private static func loose(_ window: AXElement) -> Int { window.outsidePages.count { $0.subrole == "AXTabButton" && ($0.frame?.width ?? 0) > 60 } }

    private static func window(of app: NSRunningApplication) -> AXElement? {
        let root = AXElement.app(app.processIdentifier)
        return root.element(kAXFocusedWindowAttribute) ?? root.element(kAXMainWindowAttribute)
    }

    private static func running(_ name: String) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.localizedName == name && $0.activationPolicy == .regular }
    }
}
