import AppKit
import ApplicationServices
import Foundation
import SamanthaCore
import SamanthaControl

/// Can text be put into another app's input and read back? It opens its own new window where the app allows it,
/// writes one marker sentence, checks it, and takes it out again. Where it has to use a window that is already
/// there, it only touches an empty input. It never presses Return and never sends anything.
enum AppProbe {
    struct Target: Sendable {
        let name: String
        let bundle: String
        /// Opens a window that belongs to this test.
        let open: @Sendable (URL) throws -> Void
        /// Part of the test window's title. Without a match, nothing is written. Nil for an app with one window.
        let title: String?
        /// Brings the app's input into focus when it doesn't start there.
        var focusKey: KeyCombo?
        var isTerminal = false
    }

    static let folderName = "samantha-probe"

    static let targets: [Target] = [
        Target(name: "Safari", bundle: "com.apple.Safari", open: { try openFile($0, with: "Safari") }, title: folderName),
        Target(
            name: "Chrome", bundle: "com.google.Chrome",
            open: { try shell("/usr/bin/open", "-na", "Google Chrome", "--args", "--new-window", $0.appending(path: "page.html").absoluteString) },
            title: folderName),
        Target(name: "Mail", bundle: "com.apple.mail", open: { _ in try shell("/usr/bin/open", "mailto:?subject=\(folderName)") }, title: folderName),
        Target(
            name: "Cursor", bundle: "com.todesktop.230313mzl4w4u92",
            open: { try shell("/usr/bin/open", "-na", "Cursor", "--args", "--new-window", $0.path) },
            title: folderName, focusKey: KeyCombo([.cmd], "i")),
        Target(
            name: "Grok Build", bundle: "com.apple.Terminal",
            open: { folder in
                let script = folder.appending(path: "\(folderName).command")
                try "#!/bin/zsh\ncd \"$(dirname \"$0\")\"\nexec grok\n".write(to: script, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
                try shell("/usr/bin/open", "-a", "Terminal", script.path)
            }, title: folderName, isTerminal: true),
        Target(name: "Claude", bundle: "com.anthropic.claudefordesktop", open: { _ in try shell("/usr/bin/open", "-a", "Claude") }, title: nil),
        Target(name: "Grok", bundle: "com.grokapp.desktop", open: { _ in try shell("/usr/bin/open", "-a", "Grok") }, title: nil),
    ]

    static func run(_ options: Options) async throws {
        guard AXIsProcessTrusted() else { throw BenchError("Accessibility isn't allowed yet") }
        let only = options.string("app", "")
        if options.string("dump", "") == "true" { return try dump(only) }
        for target in targets where only.isEmpty || target.name == only {
            do {
                let how = try await write(to: target)
                report("\(target.name): input found, text confirmed", true, how)
            } catch {
                report("\(target.name): input found, text confirmed", false, "\(error)")
            }
        }
    }

    private static func write(to target: Target) async throws -> String {
        let folder = URL.temporaryDirectory.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try page.write(to: folder.appending(path: "page.html"), atomically: true, encoding: .utf8)
        let marker = "Samantha probe \(Int.random(in: 1_000...9_999)), please ignore"

        try target.open(folder)
        let (app, window) = try await waitFor("its test window", seconds: 20) { () -> (NSRunningApplication, AXElement)? in
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: target.bundle) {
                let element = AXElement.app(app.processIdentifier)
                element.wakeAccessibility()
                let window = if let title = target.title {
                    element.elements(kAXWindowsAttribute).first { $0.label.contains(title) }
                } else {
                    element.element(kAXFocusedWindowAttribute) ?? element.element(kAXMainWindowAttribute)
                }
                if let window { return (app, window) }
            }
            return nil
        }
        let element = AXElement.app(app.processIdentifier)
        try await raise(app, element, window)
        if target.isTerminal { try await Task.sleep(for: .seconds(6)) }
        if let key = target.focusKey {
            try guardFocus(element, window)
            Keys.press(key, to: app.processIdentifier)
            try await Task.sleep(for: .seconds(2))
        }

        let input = try await waitFor("an input", seconds: 15) { () -> AXElement? in
            if target.isTerminal { return window.descendants().first { $0.role == kAXTextAreaRole } }
            if let focused = element.element(kAXFocusedUIElementAttribute), isInput(focused) { return focused }
            return window.descendants().filter(isInput).max { area($0) < area($1) }
        }
        let before = input.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // Someone's unfinished message must stay exactly as it is.
        if target.title == nil, !before.isEmpty { throw BenchError("its input already holds text, so it was left alone") }
        input.set(kAXFocusedAttribute, kCFBooleanTrue)
        try await Task.sleep(for: .milliseconds(300))

        // First the quiet way, which doesn't touch the clipboard.
        if !target.isTerminal, input.canSet(kAXSelectedTextAttribute) {
            input.set(kAXSelectedTextAttribute, marker as CFString)
            try await Task.sleep(for: .milliseconds(400))
            if shows(marker, input, window) {
                try await remove(marker, input, element, window, app)
                return "\(describe(input)), inserted directly"
            }
        }
        try guardFocus(element, window)
        try await Clipboard.lend(marker) {
            Keys.press(KeyCombo([.cmd], "v"), to: app.processIdentifier)
            try await Task.sleep(for: .milliseconds(700))
        }
        guard shows(marker, input, window) else { throw BenchError("pasted into \(describe(input)), but the text can't be read back") }
        try await remove(marker, input, element, window, app)
        return "\(describe(input)), pasted"
    }

    /// Takes out what was written, one character at a time, which works in every app and can't remove anything else.
    private static func remove(
        _ marker: String, _ input: AXElement, _ element: AXElement, _ window: AXElement, _ app: NSRunningApplication
    ) async throws {
        try guardFocus(element, window)
        for _ in 0..<marker.count { Keys.press(KeyCombo([], "delete"), to: app.processIdentifier) }
        try await Task.sleep(for: .milliseconds(500))
        if shows(marker, input, window) { print("  The marker is still in the test window of \(app.localizedName ?? "the app")") }
    }

    private static func isInput(_ element: AXElement) -> Bool {
        [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(element.role) && !element.isSecure
            && (element.bool(kAXEnabledAttribute) ?? true)
    }

    private static func area(_ element: AXElement) -> CGFloat { element.frame.map { $0.width * $0.height } ?? 0 }

    private static func shows(_ marker: String, _ input: AXElement, _ window: AXElement) -> Bool {
        if input.text?.contains(marker) == true { return true }
        // Web inputs often keep their text in a child instead of a value.
        return input.descendants(limit: 200).contains { $0.text?.contains(marker) == true || $0.label.contains(marker) }
    }

    private static func describe(_ element: AXElement) -> String { "\(element.role) \"\(element.label.prefix(40))\"" }

    /// Refuses to press a key unless the test's own window has the focus.
    private static func guardFocus(_ app: AXElement, _ window: AXElement) throws {
        guard app.element(kAXFocusedWindowAttribute) == window else { throw BenchError("the test window lost the focus, so nothing was typed") }
    }

    private static func raise(_ app: NSRunningApplication, _ element: AXElement, _ window: AXElement) async throws {
        app.activate()
        AXUIElementPerformAction(window.raw, kAXRaiseAction as CFString)
        window.set(kAXMainAttribute, kCFBooleanTrue)
        _ = try await waitFor("the focus", seconds: 5) { element.element(kAXFocusedWindowAttribute) == window ? true : nil }
    }

    private static func waitFor<T>(_ what: String, seconds: Int, _ find: () -> T?) async throws -> T {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if let found = find() { return found }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw BenchError("couldn't find \(what)")
    }

    /// The structure of an app's front window, roles and sizes only: names and text could be private.
    private static func dump(_ name: String) throws {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name }) else {
            throw BenchError("\(name) isn't running")
        }
        let element = AXElement.app(app.processIdentifier)
        element.wakeAccessibility()
        Thread.sleep(forTimeInterval: 1)
        guard let window = element.element(kAXFocusedWindowAttribute) else { throw BenchError("No window") }
        let roles = Dictionary(grouping: window.descendants(), by: \.role).mapValues(\.count)
        print("\(name): \(roles.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
        for input in window.descendants().filter(isInput) { print("  input: \(input.role), \(input.frame.map { "\($0)" } ?? "no frame")") }
    }

    private static func openFile(_ folder: URL, with app: String) throws {
        try shell("/usr/bin/open", "-a", app, folder.appending(path: "page.html").path)
    }

    private static func shell(_ command: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: command)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw BenchError("couldn't open the app") }
    }

    private static let page = """
        <!doctype html><meta charset="utf-8"><title>\(folderName)</title>
        <h1>Samantha test page</h1>
        <textarea aria-label="Message" rows="6" cols="60" autofocus></textarea>
        """
}

/// Key presses sent to one app.
enum Keys {
    private static let codes: [String: CGKeyCode] = [
        "v": 9, "i": 34, "l": 37, "u": 32, "a": 0, "n": 45, "delete": 51, "esc": 53,
    ]

    static func press(_ combo: KeyCombo, to pid: pid_t) {
        guard let code = codes[combo.key] else { preconditionFailure("No key code for \(combo.key)") }
        var flags: CGEventFlags = []
        if combo.modifiers.contains(.cmd) { flags.insert(.maskCommand) }
        if combo.modifiers.contains(.shift) { flags.insert(.maskShift) }
        if combo.modifiers.contains(.opt) { flags.insert(.maskAlternate) }
        if combo.modifiers.contains(.ctrl) { flags.insert(.maskControl) }
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.postToPid(pid)
            usleep(4_000)
        }
    }
}

enum Clipboard {
    /// Puts text on the clipboard for a moment, then puts back everything that was there.
    static func lend(_ text: String, _ use: () async throws -> Void) async throws {
        let board = NSPasteboard.general
        let saved = (board.pasteboardItems ?? []).map { item in
            item.types.reduce(into: [NSPasteboard.PasteboardType: Data]()) { $0[$1] = item.data(forType: $1) }
        }
        board.clearContents()
        board.setString(text, forType: .string)
        // Asks clipboard managers not to keep it.
        board.setString("", forType: .init("org.nspasteboard.TransientType"))
        defer {
            board.clearContents()
            board.writeObjects(saved.map { types in
                let item = NSPasteboardItem()
                for (type, data) in types { item.setData(data, forType: type) }
                return item
            })
        }
        try await use()
    }
}
