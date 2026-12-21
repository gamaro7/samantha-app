import AppKit
import ApplicationServices
import Foundation
import SamanthaCore
import SamanthaControl

enum AppProbe {
    struct Target: Sendable {
        let name: String
        let bundle: String
        let open: @Sendable (URL) throws -> Void
        let title: String?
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
        try await EndToEnd.needAccessibility()
        let only = options.string("app", "")
        if options.string("dump", "") == "true" { return try await dump(only, finding: options.string("find", ""), typing: options.string("type", "")) }
        if options.string("search", "") == "true" { return try await searchBox() }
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
                await Computer.wake(app.processIdentifier)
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
            await Keys.press(key, to: app.processIdentifier)
            try await Task.sleep(for: .seconds(2))
        }

        let input = try await waitFor("an input", seconds: 15) { () -> AXElement? in
            if target.isTerminal { return window.descendants().first { $0.role == kAXTextAreaRole } }
            if let focused = element.element(kAXFocusedUIElementAttribute), isInput(focused) { return focused }
            return window.descendants().filter(isInput).max { area($0) < area($1) }
        }
        let before = input.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if target.title == nil, !before.isEmpty { throw BenchError("its input already holds text, so it was left alone") }
        input.set(kAXFocusedAttribute, kCFBooleanTrue)
        try await Task.sleep(for: .milliseconds(300))

        if !target.isTerminal, input.canSet(kAXSelectedTextAttribute) {
            input.set(kAXSelectedTextAttribute, marker as CFString)
            try await Task.sleep(for: .milliseconds(400))
            if shows(marker, input, window) {
                try await remove(marker, input, element, window, app)
                return "\(describe(input)), inserted directly"
            }
        }
        try guardFocus(element, window)
        let lent = await Clipboard.put(marker)
        await Keys.press(KeyCombo([.cmd], "v"), to: app.processIdentifier)
        try? await Task.sleep(for: .milliseconds(700))
        await Clipboard.putBack(lent)
        guard shows(marker, input, window) else { throw BenchError("pasted into \(describe(input)), but the text can't be read back") }
        try await remove(marker, input, element, window, app)
        return "\(describe(input)), pasted"
    }

    private static func remove(
        _ marker: String, _ input: AXElement, _ element: AXElement, _ window: AXElement, _ app: NSRunningApplication
    ) async throws {
        try guardFocus(element, window)
        for _ in 0..<marker.count { await Keys.press(KeyCombo([], "delete"), to: app.processIdentifier) }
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
        return input.descendants().contains { $0.text?.contains(marker) == true || $0.label.contains(marker) }
    }

    private static func describe(_ element: AXElement) -> String { "\(element.role) \"\(element.label.prefix(40))\"" }

    private static func guardFocus(_ app: AXElement, _ window: AXElement) throws {
        guard app.element(kAXFocusedWindowAttribute) == window else { throw BenchError("the test window lost the focus, so nothing was typed") }
    }

    private static func raise(_ app: NSRunningApplication, _ element: AXElement, _ window: AXElement) async throws {
        app.activate()
        AXUIElementPerformAction(window.raw, kAXRaiseAction as CFString)
        window.set(kAXMainAttribute, kCFBooleanTrue)
        _ = try await waitFor("the focus", seconds: 5) { element.element(kAXFocusedWindowAttribute) == window ? true : nil }
    }

    private static func waitFor<T>(_ what: String, seconds: Int, _ find: () async -> T?) async throws -> T {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if let found = await find() { return found }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw BenchError("couldn't find \(what)")
    }

    private static func dump(_ name: String, finding words: String, typing text: String) async throws {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name }) else {
            throw BenchError("\(name) isn't running")
        }
        app.activate()
        for _ in 0..<20 where NSWorkspace.shared.frontmostApplication != app { try await Task.sleep(for: .milliseconds(100)) }
        guard NSWorkspace.shared.frontmostApplication == app else { throw BenchError("\(name) didn't come to the front") }
        let computer = Computer()
        do { _ = try await computer.photograph(longEdge: ScreenMap.longEdge) } catch { print("No picture: \(error)") }
        let start = ContinuousClock.now, screen = try await computer.look()
        print("\(screen.text)\nRead in \((ContinuousClock.now - start).formatted(.units(allowed: [.milliseconds])))")
        if !words.isEmpty { try await find(words, andType: text, with: computer) }
        for keys in ["delete", "forwarddelete", "cmd+delete", "cmd+opt+delete", "cmd+shift+delete", "cmd+opt+shift+delete", "cmd+ctrl+delete"] {
            let start = ContinuousClock.now, menu = await computer.keyMenuInFront(KeyCombo(keys)!)
            let taken = switch menu { case .item(let path): path.joined(separator: " > "); case .none: "no menu item"; case .unread: "menus that can't be read" }
            print("\(keys) takes \(taken), read in \((ContinuousClock.now - start).formatted(.units(allowed: [.milliseconds])))")
        }
    }

    private static func find(_ words: String, andType text: String, with computer: Computer) async throws {
        let found = await computer.perform([.find(words)], for: UserRequest(""))
        guard case .text(let list) = found else { return print("find \(words): \(EndToEnd.describe(found))") }
        print("find \(words):\n\(list)")
        guard !text.isEmpty else { return }
        guard let number = list.split(separator: "\n").lazy.compactMap(box).first else { throw BenchError("find gave no box to type in") }
        print("type #\(number): \(EndToEnd.describe(await computer.perform([.type(control: number, text: text)], for: UserRequest("Type \(text)"))))")
        try await computer.look()
        guard case .text(let now) = await computer.perform([.find(words)], for: UserRequest("")) else { throw BenchError("The box is gone") }
        print("find \(words) again:\n\(now)")
    }

    static func box(_ line: Substring) -> Int? {
        let words = line.split(separator: "\"", maxSplits: 1).first?.split(separator: " ") ?? []
        guard let first = words.first, first.hasPrefix("#"), let number = Int(first.dropFirst()) else { return nil }
        return ActionContext.Target(words.dropFirst().joined(separator: " "), "").isText ? number : nil
    }

    private static func searchBox() async throws {
        let folder = URL.temporaryDirectory.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "search.html")
        try searchPage.write(to: file, atomically: true, encoding: .utf8)
        let before = Set(NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").map(\.processIdentifier))
        func throwaway() -> [NSRunningApplication] {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").filter { !before.contains($0.processIdentifier) }
        }
        defer { throwaway().forEach { $0.terminate() } }
        let checks: [(page: String, typed: String, press: String?, key: String, asks: String?, name: String)] = [
            ("highlight", "Astronomer", nil, "delete", nil, "Chrome search box, a suggestion highlighted: Delete edits without asking"),
            ("owns", "Astronomer", nil, "delete", nil, "Chrome search box that owns its list, a suggestion highlighted: Delete edits without asking"),
            ("plain", "Astronomer", nil, "delete", nil, "Chrome search box, no suggestion highlighted: Delete edits without asking"),
            ("palette", "issue", nil, "return", "Delete issue", "Chrome command box, “Delete issue” highlighted: Return asks"),
            ("messages", "Astronomer", "Invoice from Dana", "delete", "Invoice from Dana", "Chrome search box left open, the user clicks a message: Delete asks"),
        ]
        for (page, typed, press, key, asks, name) in checks {
            try shell(
                "/usr/bin/open", "-na", "Google Chrome", "--args", "--user-data-dir=\(folder.appending(path: "chrome").path)", "--no-first-run",
                "--no-default-browser-check", "--new-window", file.absoluteString + "#" + page)
            let (app, window) = try await waitFor("the search window", seconds: 30) { () -> (NSRunningApplication, AXElement)? in
                for app in throwaway() {
                    await Computer.wake(app.processIdentifier)
                    if let window = AXElement.app(app.processIdentifier).elements(kAXWindowsAttribute).first(where: { $0.label.contains("search probe") }) {
                        return (app, window)
                    }
                }
                return nil
            }
            try await raise(app, AXElement.app(app.processIdentifier), window)
            let input = try await waitFor("the search box", seconds: 15) { window.descendants().first { isInput($0) && $0.label.contains("Search query") } }
            input.set(kAXFocusedAttribute, kCFBooleanTrue)
            try await Task.sleep(for: .milliseconds(500))
            let computer = Computer(), request = UserRequest("Search for \(typed)")
            _ = await computer.perform(.type(control: nil, text: typed), for: request)
            try await Task.sleep(for: .milliseconds(800))
            if let press, !(try await EndToEnd.clickByHand(press, in: window)) { throw BenchError("“\(press)” isn't on the page") }
            let isHighlighted = AXElement.app(app.processIdentifier).element(kAXFocusedUIElementAttribute)?.bool(kAXSelectedAttribute) == true
            guard let command = InstantCommand.parse("press \(key)") else { throw BenchError("“press \(key)” isn't a command") }
            let outcome = await computer.perform(command, for: UserRequest("press \(key)"))
            try await Task.sleep(for: .milliseconds(500))
            let holds = input.text ?? ""
            switch (asks, outcome) {
            case (_, _) where isHighlighted == (page == "plain"): report(name, false, "Chrome's focus was \(isHighlighted ? "" : "not ")a selected item")
            case (nil, .done) where holds == String(typed.dropLast()): report(name, true, "the box holds \(holds)")
            case (let asks?, .question(let question, _)) where question.text.contains(asks): report(name, true, question.text)
            default: report(name, false, "\(EndToEnd.describe(outcome)), the box holds \(holds)")
            }
            await Keys.press(KeyCombo([.cmd], "w"), to: app.processIdentifier)
            try await Task.sleep(for: .seconds(1))
        }
    }

    static let searchPage = """
        <!doctype html><meta charset="utf-8"><title>search probe</title>
        <form role="search"><input id="q" role="combobox" aria-autocomplete="list" aria-expanded="false" aria-controls="list" aria-label="Search query" placeholder="Search" autocomplete="off"></form>
        <div id="list" role="listbox"></div>
        <script>
        const q = document.getElementById("q"), list = document.getElementById("list"), highlights = location.hash != "#plain", palette = location.hash == "#palette";
        if (location.hash == "#owns") { q.removeAttribute("aria-controls"); q.setAttribute("aria-owns", "list"); }
        if (location.hash == "#messages") {
          const box = document.createElement("div");
          box.setAttribute("role", "listbox"); box.setAttribute("aria-label", "Messages");
          ["Invoice from Dana", "Lunch on Friday"].forEach(text => {
            const message = document.createElement("div");
            message.setAttribute("role", "option"); message.setAttribute("aria-selected", "false"); message.tabIndex = 0; message.textContent = text;
            message.addEventListener("click", () => { box.querySelectorAll("[role=option]").forEach(o => o.setAttribute("aria-selected", o === message ? "true" : "false")); message.focus(); });
            box.append(message);
          });
          document.body.append(box);
        }
        q.addEventListener("input", () => {
          list.replaceChildren();
          q.removeAttribute("aria-activedescendant");
          q.setAttribute("aria-expanded", q.value ? "true" : "false");
          if (!q.value) return;
          (palette ? ["Delete " + q.value, "Duplicate " + q.value] : ["Search for \\u201c" + q.value + "\\u201d", "@" + q.value.toLowerCase() + "_zero"]).forEach((text, i) => {
            const option = document.createElement("div"), span = document.createElement("span");
            option.id = "o" + i; option.setAttribute("role", "option"); option.setAttribute("aria-selected", i == 0 && highlights ? "true" : "false");
            span.textContent = text; option.append(span); list.append(option);
          });
          if (highlights) q.setAttribute("aria-activedescendant", "o0");
        });
        </script>
        """

    private static func openFile(_ folder: URL, with app: String) throws {
        try shell("/usr/bin/open", "-a", app, folder.appending(path: "page.html").path)
    }

    private static func shell(_ command: String, _ arguments: String...) throws { try shell(command, arguments) }

    static func shell(_ command: String, _ arguments: [String]) throws {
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

@MainActor
enum Keys {
    static func press(_ combo: KeyCombo, to pid: pid_t) {
        guard let (code, flags) = Keyboard.current()?.key(combo) else { preconditionFailure("No key code for \(combo.key)") }
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.postToPid(pid)
            usleep(4_000)
        }
    }
}
