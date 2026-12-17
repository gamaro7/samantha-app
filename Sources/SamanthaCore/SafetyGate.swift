import Foundation

public enum Decision: Equatable, Sendable {
    case allow
    case ask(Risk)
    case refuse(String)
}

/// Every action passes here first, whoever asked for it.
public struct SafetyGate: Sendable {
    public var rules: ControlRules

    public init(_ rules: ControlRules = ControlRules()) { self.rules = rules }

    public func decide(_ action: Action, _ c: ActionContext) -> Decision {
        if let only = rules.onlyApp, action.acts, !isIn(only, action, c) { return .refuse("Settings only let me work in \(only)") }
        let decision = judge(action, c)
        guard decision == .allow, rules.asksEveryTime, c.origin == .ai, action.changes else { return decision }
        if case .write(_, _, send: true) = action { return .ask(.send) }
        return .ask(.anything)
    }

    private func isIn(_ only: String, _ action: Action, _ c: ActionContext) -> Bool {
        if case .open = action {
            // The user may look at another app. She just won't do anything there.
            if c.origin == .user { return true }
            if case .app(let name)? = c.opening { return name == only }
        }
        if case .window = action, c.origin == .user { return true }
        return c.app == only
    }

    private func judge(_ action: Action, _ c: ActionContext) -> Decision {
        switch action {
        case .say, .ask, .done, .look, .wait, .point, .circle, .arrow, .clear, .scroll, .hover, .window: return .allow
        // Some apps show a password they reveal as a plain text.
        case .read: return isSecure(c.target, evenShown: true) ? Self.noPasswords : .allow
        case .copy: return isSecure(c.focus, evenShown: true) ? Self.noPasswords : .allow
        case .open: return settle(risk(opening: c.opening, c), c)
        case .type(let control, let text):
            // Letter by letter, as keys, this would be refused. `write` is there for messages.
            if c.origin == .ai, c.terminalProgram != nil, !isSecure(c.target) { return terminal(c) }
            return fill(c.target, with: text, c, risk: typing(into: c.target, text, isFocusing: control != nil, c))
        // What is on the clipboard could hold a line break, which a terminal may take as Return.
        case .paste: return c.origin == .ai && c.terminalProgram != nil ? terminal(c) : fill(c.focus, with: "", c, risk: nil)
        case .write(_, let text, let send): return write(text, send: send, c)
        case .select: return settle(c.destination.map { label($0.label, nearby: c.target?.label ?? "") } ?? .unclear, c)
        case .press(_, let kind), .click(_, _, let kind): return press(c, isDouble: kind == .double)
        case .drag:
            // Text dropped on a terminal is typed there.
            if c.terminalProgram != nil { return terminal(c) }
            return settle(Risk.worst(risk(dragging: c.target), risk(dragging: c.destination)), c)
        case .menu(let path): return choose(path, c)
        case .key(let combo): return key(combo, c)
        case .run: return rules.mayRunCommands ? .ask(.command) : Self.noCommands
        }
    }

    private static let noPasswords = Decision.refuse("password fields are never read or filled")
    private static let noCommands = Decision.refuse("running commands is switched off in Settings")

    private func settle(_ risk: Risk?, _ c: ActionContext) -> Decision {
        switch risk {
        case nil: .allow
        // The user can see what they asked for. An AI might have been talked into it.
        case .unclear where c.origin == .user: .allow
        case .send where maySend(c): .allow
        case let risk?: .ask(risk)
        }
    }

    private func maySend(_ c: ActionContext) -> Bool {
        // "Send it in Safari" would cover every website there is, so on a website only its own name counts.
        // In a mail, whoever it goes to has to be known.
        if isMail(c), c.recipients.isEmpty { return false }
        let places = c.site.map(Website.names) ?? [c.app, c.terminalProgram ?? ""].map(Words.normalized)
        return !c.hasSent && SendPermission.isGiven(by: c.said, places: places, recipients: c.recipients)
    }

    // MARK: - Writing

    private func fill(_ target: ActionContext.Target?, with text: String, _ c: ActionContext, risk: Risk?) -> Decision {
        if isSecure(target) { return Self.noPasswords }
        // Invisible control characters can press keys in a terminal.
        guard text.unicodeScalars.allSatisfy({ $0.properties.generalCategory != .control || $0 == "\n" || $0 == "\t" }) else {
            return .refuse("text can't hold control characters")
        }
        if text.contains(where: { $0.isNewline || $0 == "\t" }) {
            if c.terminalProgram != nil { return terminal(c) }
            if isMessenger(c) { return .ask(.send) }
        }
        return settle(risk ?? (target == nil ? .unclear : nil), c)
    }

    /// A button takes no text. A space presses it, and so can the click that gives it the keyboard.
    private func typing(into target: ActionContext.Target?, _ text: String, isFocusing: Bool, _ c: ActionContext) -> Risk? {
        guard let target, !target.isText else { return nil }
        return Risk.worst(.unclear, isFocusing || text.contains(where: \.isWhitespace) ? risk(pressing: target, c) : nil)
    }

    private static let shells: Set<String> = ["zsh", "bash", "sh", "fish"]

    private func write(_ text: String, send: Bool, _ c: ActionContext) -> Decision {
        let filled = fill(c.target, with: text.replacing("\n", with: " ").replacing("\t", with: " "), c, risk: nil)
        guard filled == .allow else { return filled }
        let isAssistant = c.terminalProgram.map(Self.assistants.contains) ?? false
        if let program = c.terminalProgram, !isAssistant {
            // In a shell nothing happens before Return. Another program may act on every letter.
            return send || text.contains(where: \.isNewline) || !Self.shells.contains(program) ? terminal(c) : .allow
        }
        guard send else { return .allow }
        // "!ls" runs a command in Claude Code, and "/" changes settings in most of them.
        if let first = text.first(where: { !$0.isWhitespace }), "!/#&".contains(first) { return isAssistant ? terminal(c) : .ask(.send) }
        // Return may press something else than "Send".
        return settle(Risk.worst(.send, c.defaultButton.flatMap { risk(pressing: $0, c) }), c)
    }

    private static let secrets = [
        "password", "passcode", "passphrase", "pin", "cvv", "cvc", "senha", "contrasena", "passwort", "kennwort", "mot de passe", "palavra passe",
    ]

    /// Some pages use a plain field for a password, for example after "Show password".
    static func isPassword(_ target: ActionContext.Target, evenShown: Bool = false) -> Bool {
        let label = " " + Risk.split(target.label).joined(separator: " ") + " "
        return target.isSecure || (target.isText || evenShown && target.role == "text") && secrets.contains { label.contains(" \($0) ") }
    }

    private func isSecure(_ target: ActionContext.Target?, evenShown: Bool = false) -> Bool {
        target.map { Self.isPassword($0, evenShown: evenShown) } ?? false
    }

    // MARK: - Terminals

    /// Programs that take messages. Anything else in a terminal takes commands.
    private static let assistants: Set<String> = ["grok", "claude", "codex", "gemini", "opencode", "aider", "cursor-agent", "copilot", "amp"]

    /// Keys in a terminal run commands, or say yes to an assistant that wants to run one. Only `write` can send it a message.
    private func terminal(_ c: ActionContext) -> Decision {
        c.origin == .user || rules.mayRunCommands ? .ask(.command) : Self.noCommands
    }

    // MARK: - Pressing

    private func press(_ c: ActionContext, isDouble: Bool) -> Decision {
        guard let target = c.target else { return settle(.unclear, c) }
        if let special = clipboard(target.label, c) { return special }
        var opened: Risk?
        if isDouble, !target.isText {
            // A double click opens a file, whatever it is called.
            if c.opening != nil || isFinder(c) { opened = risk(opening: c.opening, c) }
            if Self.runnable.contains((target.label as NSString).pathExtension.lowercased()) { opened = .command }
        }
        return settle(Risk.worst(risk(pressing: target, c), opened), c)
    }

    private static let runnable: Set<String> = ["command", "sh", "zsh", "tool", "terminal", "pkg", "dmg", "scpt", "workflow", "jar", "py", "exe"]

    /// These often hold a title or a whole message. On a website they can also be a button.
    private static let titleRoles: Set<String> = ["link", "text", "heading", "row", "cell", "list item"]

    private func risk(pressing target: ActionContext.Target, _ c: ActionContext) -> Risk? {
        if target.isText || target.role == "scroll bar" { return nil }
        let isTitle = Self.titleRoles.contains(target.role)
        // Outside web pages these only get selected.
        if isTitle, !target.isWeb, target.role != "link" { return nil }
        return label(target, c, mayBeTitle: isTitle)
    }

    private func risk(dragging target: ActionContext.Target?) -> Risk? {
        target.map { label($0, mayBeTitle: Self.titleRoles.contains($0.role)) } ?? .unclear
    }

    private static let closable: Set<String> = [
        "window", "tab", "button", "all", "windows", "tabs", "other", "others", "file", "document", "project", "editor", "to", "the", "right", "this",
    ]

    private func label(_ target: ActionContext.Target, _ c: ActionContext? = nil, mayBeTitle: Bool) -> Risk? {
        label(target.label, nearby: target.nearby, further: target.further, isCut: target.isCut, c, mayBeTitle: mayBeTitle)
    }

    private func label(
        _ label: String, nearby: String, further: String = "", isCut: Bool = false, _ c: ActionContext? = nil, mayBeTitle: Bool = false
    ) -> Risk? {
        let words = ["×", "✕", "✖"].contains(label) ? ["close"] : Risk.split(label)
        if let c, words.first == "close", Self.closable.isSuperset(of: words.dropFirst()) { return closing(c) }
        // In a mail app it opens a new message. Elsewhere it may post one.
        if let c, words == ["reply"] || words == ["reply", "all"], isMail(c) { return nil }
        return Risk.of(label: label, nearby: nearby, further: further, isCut: isCut, mayBeTitle: mayBeTitle)
    }

    private func closing(_ c: ActionContext) -> Risk? {
        switch c.hasUnsavedWork {
        case true?: .quit
        case false?: nil
        case nil: .unclear
        }
    }

    /// Menus and buttons that do what `copy` and `paste` do follow the same rules.
    private func clipboard(_ label: String, _ c: ActionContext) -> Decision? {
        let words = Risk.split(label)
        // "Copy Password" and "Cut and delete" are judged by their own words.
        return words.first == "paste" ? judge(.paste, c) : words == ["copy"] ? judge(.copy, c) : words == ["cut"] ? cut(c) : nil
    }

    /// Cutting text can be undone by pasting it. Cutting a whole row removes it.
    private func cut(_ c: ActionContext) -> Decision {
        c.focus.map(\.isText) == false && !isFinder(c) ? settle(.erase, c) : judge(.copy, c)
    }

    /// Menus of programming apps that build and run things.
    private static let running: Set<String> = ["Run", "Debug", "Product", "Script", "Build"]

    private func choose(_ path: [String], _ c: ActionContext) -> Decision {
        // The first is a name in the menu bar, which only opens a menu.
        let items = path.dropFirst()
        guard let last = items.last else { return settle(.unclear, c) }
        if let special = clipboard(last, c) { return special }
        var risk: Risk? = Self.running.contains(path[0]) ? .command : nil
        for item in items {
            // "Insert > Comment" and "Message > Reply" start something new.
            if ["comment", "reply", "reply all"].contains(Risk.split(item).joined(separator: " ")) { continue }
            risk = Risk.worst(risk, label(item, nearby: item, c))
        }
        if isFinder(c), ["open", "open with"].contains(Risk.split(items.first!).joined(separator: " ")) {
            risk = Risk.worst(risk, self.risk(opening: c.opening, c))
        }
        return settle(risk, c)
    }

    // MARK: - Opening

    private func risk(opening: Opening?, _ c: ActionContext) -> Risk? {
        switch opening {
        case nil: .unclear
        case .app, .folder, .document: nil
        case .program: .command
        case .link(let url): ["mailto", "x-apple.systempreferences"].contains(url.scheme?.lowercased()) ? nil : .unclear
        case .website(let url): c.origin == .user || isPlain(url, c) ? nil : .unclear
        }
    }

    private static let searches = [
        "google.com/search", "google.com/maps", "maps.google.com/", "bing.com/search", "duckduckgo.com/", "youtube.com/results", "youtube.com/watch",
        "en.wikipedia.org/", "maps.apple.com/", "github.com/search", "amazon.com/s",
    ]

    /// An address can carry what is on screen to a stranger: `example.com/?text=…`. Only an AI that was tricked would
    /// do that, so long addresses need the site to be a known search page, or named by the user.
    private func isPlain(_ url: URL, _ c: ActionContext) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        if url.query() == nil, url.fragment() == nil, url.user() == nil, url.path().count <= 60, host.count <= 40 { return true }
        let place = Website.plain(host) + url.path()
        if Self.searches.contains(where: place.hasPrefix) { return true }
        let said = " " + Words.normalized(c.said).joined(separator: " ") + " "
        return Website.names(of: host).contains { said.contains(" " + $0.joined(separator: " ") + " ") }
    }

    // MARK: - Apps

    private func isFinder(_ c: ActionContext) -> Bool { c.app == "Finder" }
    private func isMail(_ c: ActionContext) -> Bool {
        c.site.map { $0 == "mail.google.com" || $0.hasPrefix("outlook.") } ?? ["Mail", "Microsoft Outlook", "Outlook"].contains(c.app)
    }

    /// Apps and sites where Return sends what was written.
    private static let messengers: Set<String> = [
        "messages", "whatsapp", "slack", "telegram", "discord", "teams", "signal", "messenger", "wechat", "skype", "zoom", "instagram", "x",
        "claude", "chatgpt", "grok", "cursor", "codex", "gemini", "perplexity", "copilot", "linkedin", "facebook",
    ]
    private func isMessenger(_ c: ActionContext) -> Bool {
        !Self.messengers.isDisjoint(with: c.site.map { Website.names(of: $0).flatMap(\.self) } ?? Words.normalized(c.app))
    }

    /// Apps where Return starts a new line, renames a file or moves to the next cell.
    private static let editors: Set<String> = [
        "notes", "textedit", "pages", "numbers", "keynote", "word", "excel", "powerpoint", "mail", "outlook", "xcode", "stickies", "reminders",
        "obsidian", "finder", "calendar",
    ]
    private func isEditor(_ c: ActionContext) -> Bool {
        c.site.map { $0 == "docs.google.com" } ?? !Self.editors.isDisjoint(with: Words.normalized(c.app))
    }

    /// Apps where the keys for "reload" and "bold" build or run something.
    private static let runners: Set<String> = ["Script Editor", "Automator", "Shortcuts", "Xcode"]

    // MARK: - Keys

    private static let movement: Set<String> = ["tab", "esc", "up", "down", "left", "right", "home", "end", "pageup", "pagedown"]
    /// Copy, undo, tabs, zoom and the like. Everything else with a modifier could be anything.
    private static let familiar: Set<String> = [
        "a", "z", "shift+z", "f", "g", "shift+g", "s", "t", "shift+t", "n", "shift+n", "l", "h", "k", "m", "p", "r", "shift+r", "b", "i", "u",
        "[", "]", "shift+[", "shift+]", "{", "}", "+", "shift++", "=", "shift+=", "-", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", ",", "`", "space",
    ]

    private func key(_ combo: KeyCombo, _ c: ActionContext) -> Decision {
        let held = combo.modifiers, isPlain = held.isSubset(of: [.shift]), inText = c.focus?.isText ?? false
        switch combo.key {
        case "return", "enter": return returnKey(held, c)
        case "q" where held.contains(.cmd): return settle(.quit, c)
        case "w" where held.contains(.cmd): return settle(closing(c), c)
        case "v" where held.contains(.cmd): return judge(.paste, c)
        case "c" where held == [.cmd]: return judge(.copy, c)
        case "x" where held == [.cmd]: return cut(c)
        case "delete", "forwarddelete":
            // In text it removes a letter or a word. Anywhere else it removes whatever is selected.
            return inText || c.terminalProgram != nil ? fill(c.focus, with: "", c, risk: nil) : settle(.erase, c)
        case "o" where held == [.cmd], "down" where held == [.cmd]:
            return isFinder(c) && !inText ? settle(risk(opening: c.opening, c), c) : .allow
        // Sends at once in Mail.
        case "d" where held == [.cmd, .shift]: return .ask(.send)
        case let key where Self.movement.contains(key):
            // Tab accepts a suggestion in a terminal, and Shift-Tab changes what an assistant may do by itself.
            if c.terminalProgram != nil, key == "tab", held.isEmpty || held == [.shift] { return terminal(c) }
            return held.isSubset(of: [.shift, .opt, .ctrl]) || held == [.cmd] || held == [.cmd, .shift] ? .allow : settle(.unclear, c)
        case let key where isPlain || held == [.ctrl] && c.terminalProgram != nil:
            // "y" says yes to whatever a terminal is asking, and "#" deletes a message in Gmail.
            if c.terminalProgram != nil { return terminal(c) }
            if inText { return fill(c.focus, with: "", c, risk: nil) }
            return key == "space" ? pressFocus(c) : settle(.unclear, c)
        case let key:
            guard held.contains(.cmd), held.isSubset(of: [.cmd, .shift]) else { return settle(.unclear, c) }
            if Self.runners.contains(c.app), ["r", "u", "b", "i"].contains(key) { return settle(.command, c) }
            return settle(Self.familiar.contains((held.contains(.shift) ? "shift+" : "") + key) ? nil : .unclear, c)
        }
    }

    private static let launchers: Set<String> = ["Spotlight", "Raycast", "Alfred", "LaunchBar"]

    /// Return in a browser's address field. Search words are fine, and an address follows the same rule as `open`.
    private func risk(visiting text: String?, _ c: ActionContext) -> Risk? {
        guard let text else { return .unclear }
        if case .website? = Opening(text) { return risk(opening: Opening(text), c) }
        return text.contains(/^\s*\S+:|^\s*[\/~]/) ? .unclear : nil
    }

    private func pressFocus(_ c: ActionContext) -> Decision {
        var c = c
        c.target = c.focus
        return press(c, isDouble: false)
    }

    /// Return can start a new line, search, press a button, send a message or run a command.
    private func returnKey(_ held: Set<KeyCombo.Modifier>, _ c: ActionContext) -> Decision {
        // That would sign in.
        if isSecure(c.focus) { return .ask(.password) }
        if c.terminalProgram != nil { return terminal(c) }
        let button = c.defaultButton.flatMap { risk(pressing: $0, c) }
        guard let focus = c.focus, focus.isText else {
            if let focus = c.focus, !Self.titleRoles.contains(focus.role) || focus.isWeb { return settle(Risk.worst(button, risk(pressing: focus, c)), c) }
            // Without a focused control, Return goes to the default button.
            return settle(c.defaultButton != nil ? button : isEditor(c) ? nil : .unclear, c)
        }
        // A new line, except in pages that run code with it.
        if focus.role == "text area", held == [.shift] || held == [.opt] { return isMessenger(c) || isEditor(c) ? .allow : settle(.unclear, c) }
        guard held.isSubset(of: [.shift, .opt]) else { return .ask(.send) }
        let label = Risk.split(focus.label)
        // A page can call its own field whatever it likes.
        if !focus.isWeb, label.starts(with: ["address", "and", "search"]) || label.starts(with: ["smart", "search"]) { return settle(risk(visiting: focus.value, c), c) }
        if let button { return settle(button, c) }
        // These open or run whatever they find.
        if Self.launchers.contains(c.app) { return settle(.unclear, c) }
        if focus.role == "search field" { return .allow }
        if isMessenger(c) { return .ask(.send) }
        if ["search", "find", "filter"].contains(label.first) { return .allow }
        if isEditor(c) { return .allow }
        return settle(c.defaultButton == nil ? Risk.worst(.unclear, Risk.of(label: "ok", nearby: focus.nearby, further: focus.further)) : nil, c)
    }
}
