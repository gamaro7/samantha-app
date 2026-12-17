import ApplicationServices
import Foundation
import SamanthaCore

/// Writing a message into another app, or into an assistant that runs in a terminal.
extension Computer {
    func aimToWrite(_ name: String, _ text: String, send: Bool, _ request: Request) async throws -> Aim {
        let app = await Desktop.running(named: name)
        if let program = Assistant.program(named: name, hasApp: app != nil) { return try await aimAtTerminal(program, text, send: send, request) }
        var target = app
        if target == nil {
            guard case .app(let installed)? = Opening(name, apps: Array(await Desktop.installed.keys), home: .homeDirectory) else {
                throw Problem("I can't find “\(name)”.")
            }
            try await Desktop.open(.app(installed))
            for _ in 0..<40 where target == nil {
                try await Task.sleep(for: .milliseconds(250))
                target = await Desktop.running(named: installed)
            }
        }
        guard let target, !target.isSamantha else { throw Problem("\(name) didn't open.") }
        let (field, reading) = try await messageField(in: target)
        guard let index = reading.index(of: field) else { throw Problem("I can't find where to write in \(target.name).") }
        var context = context(target, reading, request)
        context.target = reading.tree.target(index)
        context.focus = context.target
        context.recipients = people(reading, in: target)
        context.defaultButton = reading.tree.defaultButton(from: index).map(reading.tree.target)
        // "Write it in Terminal" is for whatever runs there, which may be a shell.
        context.terminalProgram = terminalProgram(target, context.target, reading.window)
        let action = Action.write(app: target.name, text: text, send: send)
        if send, let old = field.text, !Self.isEmpty(old, reading.tree.nodes[index]) {
            throw Problem("There is already something written in \(target.name), so I left it alone.")
        }
        return Aim(action: action, app: target, window: reading.window, context: context, element: field)
    }

    /// What some apps report as the text of an empty field is its grey hint.
    static func isEmpty(_ text: String, _ node: ScreenTree.Node) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: "\u{FEFF}\u{200B}\u{FFFC}")))
        return text.isEmpty || [node.placeholder, node.title, node.description].contains(text)
    }

    private func messageField(in app: App) async throws -> (AXElement, Reading) {
        var hasAsked = false
        for attempt in 0..<12 {
            if let window = window(of: app) {
                let reading = Reading.window(window, focus: app.element.element(kAXFocusedUIElementAttribute))
                if let index = reading.tree.messageField() { return (reading.elements[index], reading) }
                // Cursor's chat may be closed. This opens it, and is pressed once, because it also closes it.
                if attempt >= 4, !hasAsked, app.name == "Cursor" {
                    hasAsked = true
                    guard await Desktop.bringForward(app) else { break }
                    try await key(KeyCombo([.cmd], "i"))
                }
            }
            if attempt == 0 { Self.wake(app) }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw Problem("I can't find where to write in \(app.name).")
    }

    // MARK: - Terminals

    private func aimAtTerminal(_ program: String, _ text: String, send: Bool, _ request: Request) async throws -> Aim {
        let name = Assistant.name(of: program)
        var found: [(app: App, window: AXElement, tab: AXElement?)] = []
        for app in await Desktop.running(where: { Terminals.apps.contains($0) }) {
            let running = Terminals.programs(under: app.pid)
            guard running.contains(program) else { continue }
            let places = app.element.elements(kAXWindowsAttribute).flatMap { window -> [(AXElement, AXElement?, String)] in
                let tabs = window.elements(kAXTabsAttribute).isEmpty
                    ? window.children.first { $0.role == kAXTabGroupRole }?.children.filter { $0.role == kAXRadioButtonRole } ?? [] : window.elements(kAXTabsAttribute)
                return tabs.count > 1 ? tabs.map { (window, $0, $0.label) } : [(window, nil, window.label)]
            }
            // With one tab there is no doubt, whatever its title says.
            found += places.filter { places.count == 1 || Terminals.names(program, in: $0.2) }.map { (app, $0.0, $0.1) }
        }
        if found.count > 1 {
            // The one in front is the one they mean.
            let front = await Desktop.front
            found = found.filter { $0.app == front && $0.window == window(of: $0.app) && ($0.tab == nil || $0.tab?.bool(kAXValueAttribute) == true) }
            guard found.count == 1 else { throw Problem("More than one terminal runs \(name). Bring the right one to the front.") }
        }
        guard let place = found.first else { throw Problem("I can't find \(name) in a terminal.") }
        place.tab?.perform(kAXPressAction)
        place.window.perform(kAXRaiseAction)
        place.window.set(kAXMainAttribute, kCFBooleanTrue)
        try await Task.sleep(for: .milliseconds(60))
        guard let field = place.window.descendants(limit: 200, within: .milliseconds(300)).first(where: { $0.role == kAXTextAreaRole }) else {
            throw Problem("\(place.app.name) doesn't let me read its window.")
        }
        var context = context(place.app, Reading.chain(field), request)
        context.target = .init("text area", "Terminal", isWeb: false)
        context.focus = context.target
        // Read again from the window that is in front now, because that is where the keys go.
        context.terminalProgram = window(of: place.app) == place.window ? Terminals.program(under: place.app.pid, title: place.window.label) : ""
        guard context.terminalProgram == program else { throw Problem("I can't tell which terminal runs \(name).") }
        return Aim(action: .write(app: name, text: text, send: send), app: place.app, window: place.window, context: context, element: field)
    }

    // MARK: - Writing

    func write(_ aim: Aim) async throws {
        guard case .write(let name, let text, let send) = aim.action, let field = aim.element else { return }
        let front = await Desktop.front, isTerminal = aim.context.terminalProgram != nil
        guard await Desktop.bringForward(aim.app) else { throw Problem("\(aim.app.name) didn't come to the front.") }
        if !isTerminal { try await focus(field, aim) }
        // Pasted as one piece, so that line breaks don't send it and "@" or ":" don't open a list.
        let before = isTerminal ? field.visibleText : field.text
        let watch = send && (isTerminal ? Assistant.program(named: name, hasApp: false) != nil : isAssistant(aim.app.name))
            ? (aim.window ?? field.window).map { AnswerWatch(name, window: $0, terminal: isTerminal ? field : nil, sent: text) } : nil
        let lent = await Clipboard.put(text)
        do {
            try await key(KeyCombo([.cmd], "v"))
            try await Task.sleep(for: .milliseconds(250))
            try await wait(for: "I can't see the text in \(name), so I stopped.", 2_000) { Self.arrived(text, in: field, isTerminal, since: before ?? "") }
        } catch {
            await Clipboard.putBack(lent)
            throw error
        }
        await Clipboard.putBack(lent)
        guard send else { return await goBack(to: front) }

        // The last moment anything can have changed.
        try Task.checkCancellation()
        guard await Desktop.front == aim.app, isTerminal ? window(of: aim.app) == field.window : hasFocus(field, in: aim.app) else {
            throw Problem("\(name) lost the keyboard, so I didn't send it.")
        }
        // Whoever it goes to, it has to be the one that was judged.
        let old = aim.context.recipients, now = isTerminal ? old : recipients(aim), unreadable = ActionContext.unreadable
        guard now == old || old.contains(unreadable) && now.filter({ $0 != unreadable }) == old.filter({ $0 != unreadable }) else {
            throw Problem("It would go to someone else now, so I didn't send it.")
        }
        if isTerminal, Terminals.program(under: aim.app.pid, title: window(of: aim.app)?.label ?? "") != aim.context.terminalProgram {
            throw Problem("\(name) isn't running there any more, so I didn't send it.")
        }
        if aim.app.name == "Mail" {
            try menuItem(["Message", "Send"], in: aim.app).0.perform(kAXPressAction)
        } else {
            try await key(KeyCombo([], "return"))
            if !isTerminal, field.text != nil {
                try await wait(for: "I wrote it in \(name), but it doesn't look sent.", 3_000) { !Self.holds(field.text, text, since: "") }
            }
        }
        self.watch = watch
        await goBack(to: front)
    }

    private func goBack(to app: App?) async {
        if gate.rules.goesBack, let app, !app.isSamantha, await Desktop.front != app { _ = await Desktop.bringForward(app) }
    }

    private static func arrived(_ text: String, in field: AXElement, _ isTerminal: Bool, since old: String) -> Bool {
        if isTerminal {
            let now = field.visibleText
            // Long texts are shown as "[Pasted text #1 +12 lines]".
            return holds(now, text, since: old) || now != old && now?.contains(/\[Pasted/) == true
        }
        return holds(field.text, text, since: old)
            // Fields in web pages can keep their text in a child.
            || field.descendants(limit: 200, within: .milliseconds(200)).contains { holds($0.text, text, since: "") }
    }
}
