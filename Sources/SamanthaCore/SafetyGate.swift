import Foundation

public enum Decision: Equatable, Sendable {
    case allow
    case ask(Risk)
    case refuse(String)
}

public struct SafetyGate: Sendable {
    public var rules: ControlRules

    public init(_ rules: ControlRules = ControlRules()) { self.rules = rules }

    public func decide(_ action: Action, _ c: ActionContext) -> Decision {
        if c.isMacPrompt, action.touchesTheAppInFront { return .refuse(Self.yoursToAnswer) }
        if let only = rules.onlyApp, action.acts, !isIn(only, action, c) { return .refuse("Settings only let me work in \(only)") }
        if c.place == .phone, c.isOwn, isOnlyAtTheMac(action, c) { return .refuse("that can only be changed at the Mac") }
        if c.origin == .ai, c.isOwn, isPairing(action, c) { return .refuse("only you can copy the link or confirm the number that pairs a device") }
        let decision = judge(action, c)
        if case .ask(let risk) = decision, c.origin == .ai, !rules.asksEveryTime, !(risk == .send && c.sentBefore), !c.isOwn || isWanted(action, c), isAskedFor(risk, action, c) { return .allow }
        guard decision == .allow, rules.asksEveryTime || c.isOwn && !isWanted(action, c), c.origin == .ai, action.changes else { return decision }
        if case .write(_, _, send: true) = action { return .ask(.send) }
        return .ask(.anything)
    }

    public static let yoursToAnswer = "macOS itself is asking, and only you can answer that"

    private static let switches: Set<String> = ["switch", "checkbox"]
    private static let moving: Set<String> = ["row", "cell", "list item", "tab", "link", "heading", "disclosure triangle", "pop-up button", "menu button", "menu", "scroll bar"]

    private func isWanted(_ action: Action, _ c: ActionContext) -> Bool {
        guard let acted = acted(action, c) else { return false }
        if case .type(_, let text) = action, !isQuoted(text, in: c.said) { return false }
        if Self.isMoving(action, acted) { return true }
        guard !RequestKind.onlyAsks(c.said) else { return false }
        let asked = c.said.replacing(Self.quotes, with: "")
        guard case .select = action, let list = c.target else {
            return RequestKind.names(acted.label, in: asked) && (!Self.switches.contains(acted.role) || RequestKind.switches(acted.label, in: asked))
        }
        let named = [list.label, acted.label].filter { RequestKind.names($0, in: asked) }
        return named.count == 2 || SoundUse(rawValue: list.label) == nil && named.contains(where: RequestKind.isDistinct)
    }

    private func acted(_ action: Action, _ c: ActionContext) -> (role: String, label: String)? {
        if case .menu(let path) = action { path.last.map { ("menu item", $0) } } else { c.named(by: action).map { ($0.role, $0.label) } }
    }

    private func isOnlyAtTheMac(_ action: Action, _ c: ActionContext) -> Bool {
        let control = acted(action, c)
        if c.window == SettingsPane.permissions.rawValue { return action.changes && control.map { Self.isMoving(action, $0) } != true }
        if Self.pairing.contains(c.window) { return control.flatMap { Words.normalized($0.label).first }.map(["pair", "copy", "change"].contains) == true }
        return false
    }

    private func isPairing(_ action: Action, _ c: ActionContext) -> Bool {
        Self.pairing.contains(c.window) && acted(action, c).map { [["pair"], ["copy", "link"]].contains(Words.normalized($0.label)) } == true
    }

    private static let pairing: Set<String> = [SettingsPane.remote.rawValue, Samantha.setupWindow]

    private static func isMoving(_ action: Action, _ acted: (role: String, label: String)) -> Bool {
        if case .key(let combo) = action, !combo.modifiers.contains(.cmd), !["esc", "tab"].contains(combo.key) { return false }
        return moving.contains(acted.role) || acted.label.hasSuffix("…") || acted.label.hasSuffix("...")
    }

    private func isAskedFor(_ risk: Risk, _ action: Action, _ c: ActionContext) -> Bool {
        if risk == .grant { return isGiven(acted(action, c)?.label ?? "", c) }
        guard risk.mustBeNamed, !Risk.mentionsMoney(c.said), isQuoted(written(action, c), in: c.said) else { return false }
        if risk == .send, !isForThoseNamed(c) { return false }
        let named = if case .menu(let path) = action { path.last } else { c.named(by: action)?.label }
        let own = risk == .send ? [] : Risk.phrases(of: risk, in: Risk.split(named ?? ""))
        guard risk == .send || !own.isEmpty else { return false }
        let here = Set(names(c) + Words.normalized(c.app))
        return RequestKind.orders(c.said.replacing(Self.quotes, with: "")).contains { clause in
            let asked = Risk.phrases(of: risk, in: clause)
            return !asked.isEmpty && (own.isEmpty || asked.contains(where: own.contains)) && RequestKind.places(in: clause).allSatisfy(here.contains)
        }
    }

    private func isGiven(_ label: String, _ c: ActionContext) -> Bool {
        let said = c.said.replacing(Self.quotes, with: ""), grant = Risk.Grant(label: label)
        guard grant != nil || Self.agreeing.contains(Risk.split(label).joined(separator: " ")) || RequestKind.names(label, in: said) else { return false }
        return RequestKind.orders(any: (grant ?? .access).orders, in: said)
    }

    private static let agreeing: Set<String> = ["ok", "okay", "yes", "continue", "confirm", "accept", "agree", "approve", "enable"]

    private func isForThoseNamed(_ c: ActionContext) -> Bool {
        let place = Set(names(c) + Words.normalized(c.app))
        let named = RequestKind.people(in: c.said.replacing(Self.quotes, with: "")).map { Set($0).subtracting(place) }.filter { !$0.isEmpty }
        guard !named.isEmpty else { return true }
        let said = Set(Self.addresses(in: c.said))
        return !c.recipients.isEmpty && c.recipients.allSatisfy { recipient in
            let addresses = Self.addresses(in: recipient), shown = Set(Risk.split(recipient))
            guard addresses.isEmpty else { return said.isSuperset(of: addresses) }
            return !shown.isEmpty && named.contains { $0.isSubset(of: shown) || shown.isSubset(of: $0) }
        }
    }

    private static func addresses(in text: String) -> [String] { text.matches(of: /[^\s<>()\[\],;:"“”]+@[^\s<>()\[\],;:"“”]+/).map { $0.output.lowercased().trimmingCharacters(in: .punctuationCharacters) } }

    private func written(_ action: Action, _ c: ActionContext) -> String? {
        switch action {
        case .write(_, let text, _), .type(_, let text): text
        default: c.focus.flatMap { $0.isText ? $0.value : nil }
        }
    }

    private static var quotes: Regex<(Substring, Substring)> { /[“"]([^”"]+)[”"]/ }

    private func isQuoted(_ text: String?, in said: String) -> Bool {
        let quoted = said.matches(of: Self.quotes).map { Words.normalized(String($0.output.1)) }
        return quoted.isEmpty || text.map { quoted.contains(Words.normalized($0)) } == true
    }

    private func isIn(_ only: String, _ action: Action, _ c: ActionContext) -> Bool {
        if case .settings = action { return true }
        if [.cover, .lock].contains(action) { return true }
        if case .open = action {
            if c.origin == .user { return true }
            if case .app(let name)? = c.opening { return name == only }
        }
        if case .window = action, c.origin == .user { return true }
        return c.app == only
    }

    private func judge(_ action: Action, _ c: ActionContext) -> Decision {
        switch action {
        case .say, .ask, .done, .ignore, .resume, .look, .find, .wait, .point, .circle, .arrow, .clear, .scroll, .glide, .hover, .window, .settings, .history, .until, .face, .learn, .goal: return .allow
        case .read: return isSecure(c.target, evenShown: true) ? Self.noPasswords : .allow
        case .copy: return isSecure(c.focus, evenShown: true) ? Self.noPasswords : .allow
        case .open(let name): return settle(isStandIn(c.opening, for: name) ? .substitute : risk(opening: c.opening, c), c)
        case .type(let control, let text):
            if c.origin == .ai, c.terminalProgram != nil, !isSecure(c.target) { return terminal(c) }
            return fill(c.target, with: text, c, risk: typing(into: c.target, text, isFocusing: control != nil, c))
        case .paste:
            if isSecure(c.focus) { return Self.noPasswords }
            if c.origin == .ai, !c.hasCopied, !isPasteAskedFor(c) { return Self.nothingCopied }
            return c.origin == .ai && c.terminalProgram != nil ? terminal(c) : fill(c.focus, with: "", c, risk: nil)
        case .write(_, let text, let send): return write(text, send: send, c)
        case .select: return settle(c.destination.map { risk(choosing: $0.label, nearby: c.target?.label ?? "") } ?? .unclear, c)
        case .press(_, let kind), .click(_, _, let kind): return press(c, isDouble: kind == .double)
        case .slide: return press(c, isDouble: false)
        case .drag:
            if c.terminalProgram != nil { return terminal(c) }
            return settle(Risk.worst(risk(dragging: c.target), risk(dragging: c.destination)), c)
        case .menu(let path): return choose(path, c)
        case .key(let combo): return key(combo, c)
        case .run: return rules.mayRunCommands ? .ask(.command) : Self.noCommands
        case .cover: return isNamed(Self.covering, c) ? .allow : isNamed(Self.locking, c) ? Self.locksInstead : .ask(.cover)
        case .lock: return isNamed(Self.locking, c) ? .allow : .ask(.lock)
        case .unlock: return c.origin == .user && c.place == .phone && c.isCheckedByFaceID && c.isLocked ? .allow : Self.onlyThePhoneUnlocks
        }
    }

    private static let covering = ["cover", "hid", "black", "blank", "block", "shield"], locking = ["lock", "secure"]

    private func isNamed(_ stems: [String], _ c: ActionContext) -> Bool { c.origin == .user || RequestKind.says(any: stems, ofThisMac: c.said.replacing(Self.quotes, with: "")) }

    private static let noPasswords = Decision.refuse("password fields are never read or filled")
    private static let noCommands = Decision.refuse("running commands is switched off in Settings")
    private static let locksInstead = Decision.refuse("the user asked for the lock, not the cover, so call lock")
    private static let onlyThePhoneUnlocks = Decision.refuse("only your paired device unlocks this Mac, after Face ID, while it is locked")
    private static let nothingTakesReturn = Decision.refuse("the page itself has the focus, not one of its fields or buttons: click the one you mean first")
    private static let nothingCopied = Decision.refuse("nothing was copied for this task, and the clipboard may hold something private")

    private func isPasteAskedFor(_ c: ActionContext) -> Bool {
        let said = c.said.replacing(Self.quotes, with: "")
        return RequestKind.orders(said).joined().contains { ["paste", "pasting"].contains($0) } || !Set(Words.normalized(said)).isDisjoint(with: ["clipboard", "copied"])
    }

    public func sends(_ action: Action, _ c: ActionContext) -> Bool {
        var probe = c
        (probe.origin, probe.said) = (.ai, "Do it")
        return decide(action, probe) == .ask(.send)
    }

    public static func copies(_ action: Action, _ c: ActionContext) -> Bool {
        let label: String? = switch action {
        case .copy: "Copy"
        case .key(let combo): combo.modifiers == [.cmd] && ["c", "x"].contains(combo.key) ? "Copy" : nil
        case .menu(let path): path.last
        case .press, .click: c.target?.label
        default: nil
        }
        return label.map { ["copy", "cut"].contains(Risk.split($0).first) } == true
    }

    private func settle(_ risk: Risk?, _ c: ActionContext) -> Decision {
        guard let risk else { return .allow }
        return risk.alwaysAsks || c.origin == .ai && (risk.mustBeNamed || RequestKind.onlyAsks(c.said)) ? .ask(risk) : .allow
    }

    private func message(_ text: String?) -> Risk {
        text?.first(where: { !$0.isWhitespace }).map { "!/#&".contains($0) } == true ? .command : .send
    }

    private func fill(_ target: ActionContext.Target?, with text: String, _ c: ActionContext, risk: Risk?) -> Decision {
        if isSecure(target) { return Self.noPasswords }
        guard text.unicodeScalars.allSatisfy({ $0.properties.generalCategory != .control || $0 == "\n" || $0 == "\t" }) else {
            return .refuse("text can't hold control characters")
        }
        if text.contains(where: { $0.isNewline || $0 == "\t" }) {
            if c.terminalProgram != nil { return terminal(c) }
            if isMessenger(c) { return settle(message(text), c) }
        }
        return settle(risk ?? (target == nil ? .unclear : nil), c)
    }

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
            return send || text.contains(where: \.isNewline) || !Self.shells.contains(program) ? terminal(c) : .allow
        }
        guard send else { return .allow }
        if isAssistant, message(text) == .command { return terminal(c) }
        return settle(Risk.worst(message(text), c.defaultButton.flatMap { risk(pressing: $0, c) }), c)
    }

    private static let secrets = Secret.words + ["pin"]

    static func isPassword(_ target: ActionContext.Target, evenShown: Bool) -> Bool {
        return target.isSecure || (target.isText || evenShown && target.role == "text") && Secret.mentions(secrets, in: target.label)
    }

    private func isSecure(_ target: ActionContext.Target?, evenShown: Bool = false) -> Bool {
        target.map { Self.isPassword($0, evenShown: evenShown) } ?? false
    }

    private static let assistants = Set(Assistant.programs.map(\.program))

    private func terminal(_ c: ActionContext) -> Decision {
        c.origin == .user || rules.mayRunCommands ? .ask(.command) : Self.noCommands
    }

    private func press(_ c: ActionContext, isDouble: Bool) -> Decision {
        guard let target = c.target else { return settle(.unclear, c) }
        if let special = clipboard(target.label, c) { return special }
        var opened: Risk?
        if isDouble || target.role == "dock item", !target.isText {
            if c.opening != nil || isFinder(c) { opened = risk(opening: c.opening, c) }
            if Self.runnable.contains((target.label as NSString).pathExtension.lowercased()) { opened = .command }
        }
        let pressing = risk(pressing: target, c)
        let typed = pressing == .send && isMessenger(c) ? message(c.focus?.value) : nil
        return settle(Risk.worst(pressing, Risk.worst(opened, typed)), c)
    }

    private static let runnable: Set<String> = ["command", "sh", "zsh", "tool", "terminal", "pkg", "dmg", "scpt", "workflow", "jar", "py", "exe"]

    private static let titleRoles: Set<String> = ["link", "text", "heading", "row", "cell", "list item"]

    private func risk(pressing target: ActionContext.Target, _ c: ActionContext) -> Risk? {
        if target.isText || target.role == "scroll bar" { return nil }
        let isTitle = Self.titleRoles.contains(target.role)
        if isTitle, !target.isWeb, target.role != "link" { return nil }
        let risk = label(target, c, mayBeTitle: isTitle)
        if !isTitle, givesAccess(target.label, nearby: "\(target.nearby) \(target.further)", risk) { return .grant }
        return risk == .share && target.role == "menu button" ? nil : risk
    }

    private func givesAccess(_ label: String, nearby: String, _ risk: Risk?) -> Bool {
        (risk == nil || risk == .unclear) && Risk.Grant(label: label) != nil && !Risk.isAboutCookies("\(label) \(nearby)")
    }

    private func risk(choosing label: String, nearby: String, _ c: ActionContext? = nil) -> Risk? {
        let risk = self.label(label, nearby: nearby, c)
        return givesAccess(label, nearby: nearby, risk) ? .grant : risk
    }

    private func risk(dragging target: ActionContext.Target?) -> Risk? {
        target.map { label($0, mayBeTitle: Self.titleRoles.contains($0.role)) } ?? .unclear
    }

    private static let closable: Set<String> = [
        "window", "tab", "button", "all", "windows", "tabs", "other", "others", "file", "document", "project", "editor", "to", "the", "right", "this",
    ]

    private func label(_ target: ActionContext.Target, _ c: ActionContext? = nil, mayBeTitle: Bool) -> Risk? {
        label(target.label, nearby: target.nearby, further: target.further, isCut: target.isCut, c, mayBeTitle: mayBeTitle, opensPage: target.opensPage)
    }

    private func label(
        _ label: String, nearby: String, further: String = "", isCut: Bool = false, _ c: ActionContext? = nil, mayBeTitle: Bool = false, opensPage: Bool = false
    ) -> Risk? {
        let words = ["×", "✕", "✖"].contains(label) ? ["close"] : Risk.split(label)
        if let c, words.first == "close", Self.closable.isSuperset(of: words.dropFirst()) { return closing(c) }
        if let c, words == ["reply"] || words == ["reply", "all"], isMail(c) { return nil }
        let isOrdered = c.map { RequestKind.names(label, in: $0.said.replacing(Self.quotes, with: "")) } ?? false
        return Risk.of(label: label, nearby: nearby, further: further, isCut: isCut, mayBeTitle: mayBeTitle, opensPage: opensPage, isOrdered: isOrdered)
    }

    private func closing(_ c: ActionContext) -> Risk? {
        switch c.hasUnsavedWork {
        case true?: .quit
        case false?: nil
        case nil: .unclear
        }
    }

    private func clipboard(_ label: String, _ c: ActionContext) -> Decision? {
        let words = Risk.split(label)
        return words.first == "paste" ? judge(.paste, c) : words == ["copy"] ? judge(.copy, c) : words == ["cut"] ? cut(c) : nil
    }

    private func cut(_ c: ActionContext) -> Decision {
        c.focus.map(\.isText) == false && !isFinder(c) ? settle(.erase, c) : judge(.copy, c)
    }

    private static let running: Set<String> = ["Run", "Debug", "Product", "Script", "Build"]

    private func choose(_ path: [String], _ c: ActionContext) -> Decision {
        let items = path.dropFirst()
        guard let last = items.last else { return settle(.unclear, c) }
        if let special = clipboard(last, c) { return special }
        if path == ["Apple", "Lock Screen"] { return judge(.lock, c) }
        var risk: Risk? = Self.running.contains(path[0]) ? .command : nil
        for item in items {
            if ["comment", "reply", "reply all"].contains(Risk.split(item).joined(separator: " ")) { continue }
            risk = Risk.worst(risk, self.risk(choosing: item, nearby: item, c))
        }
        if isFinder(c), ["open", "open with"].contains(Risk.split(items.first!).joined(separator: " ")) {
            risk = Risk.worst(risk, self.risk(opening: c.opening, c))
        }
        return settle(risk, c)
    }

    private func risk(opening: Opening?, _ c: ActionContext) -> Risk? {
        switch opening {
        case nil: isFinder(c) ? .command : .unclear
        case .app, .folder, .document: nil
        case .program: .command
        case .link(let url): ["mailto", "x-apple.systempreferences"].contains(url.scheme?.lowercased()) ? nil : .command
        case .website(let url): isPlain(url, c) ? nil : .leak
        }
    }

    private func isStandIn(_ opening: Opening?, for name: String) -> Bool {
        guard case .website = opening, case .app = Opening(name) else { return false }
        return true
    }

    private static let searches = [
        "google.com/search", "google.com/maps", "maps.google.com/", "bing.com/search", "duckduckgo.com/", "youtube.com/results", "youtube.com/watch",
        "en.wikipedia.org/", "maps.apple.com/", "github.com/search", "amazon.com/s",
    ]

    private func isPlain(_ url: URL, _ c: ActionContext) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        if Website.isThisMac(host) { return true }
        let isPortNamed = url.port.map { c.said.contains(":\($0)") } ?? true
        guard url.user() == nil, isPortNamed, !Website.passesOn(url.path()) else { return false }
        let place = Website.plain(host) + url.path()
        if Self.searches.contains(where: place.hasPrefix) { return true }
        guard !Website.holdsAddress(url.query(percentEncoded: false)) else { return false }
        if Website.isNamed(host, in: c.said) { return true }
        guard url.fragment() == nil, host.count <= 40 else { return false }
        if RequestKind.names(site: Website.brand(of: host), in: c.said), isInOwnWords(url, host, Words.normalized(c.said)) { return true }
        guard url.query() == nil, url.path().count <= 60 else { return false }
        return Website.isHome(host) && ["", "/"].contains(url.path()) || Website.isWellKnown(host)
    }

    private static let mostAddedLetters = 20

    private func isInOwnWords(_ url: URL, _ host: String, _ said: [String]) -> Bool {
        let parts = Website.subdomains(of: host) + url.path(percentEncoded: true).split(separator: "/").map(String.init)
            + (url.query(percentEncoded: true) ?? "").split(whereSeparator: "&=".contains).map(String.init)
        var added = "", own = 0
        for part in parts {
            guard let text = part.replacing("+", with: " ").removingPercentEncoding else { return false }
            let words = Words.normalized(text)
            if Words.appears(words, in: said) {
                own += words.count
            } else {
                guard text.allSatisfy({ $0.isLetter || "-_.:[]".contains($0) }) else { return false }
                added += words.joined()
            }
        }
        return added.count <= Self.mostAddedLetters && own <= said.count
    }

    private func isFinder(_ c: ActionContext) -> Bool { c.app == "Finder" }
    private func isMail(_ c: ActionContext) -> Bool {
        c.site.map { $0 == "mail.google.com" || $0.hasPrefix("outlook.") } ?? ["Mail", "Microsoft Outlook", "Outlook"].contains(c.app)
    }

    private static let messengers: Set<String> = [
        "messages", "whatsapp", "slack", "telegram", "discord", "teams", "signal", "messenger", "wechat", "skype", "zoom", "instagram", "x", "linkedin",
        "facebook",
    ]
    private static let sendingFields = ScreenTree.messageWords.subtracting(["body"])
    private func isMessenger(_ c: ActionContext) -> Bool { isChat(c) || Assistant.isApp(c.app) || names(c).contains(where: Assistant.isApp) }
    private func isChat(_ c: ActionContext) -> Bool { names(c).contains(where: Self.messengers.contains) }
    private func names(_ c: ActionContext) -> [String] { c.site.map { Website.names(of: $0).flatMap(\.self) } ?? Words.normalized(c.app) }

    private static let editors: Set<String> = [
        "notes", "textedit", "pages", "numbers", "keynote", "word", "excel", "powerpoint", "mail", "outlook", "xcode", "stickies", "reminders",
        "obsidian", "finder", "calendar",
    ]
    private func isEditor(_ c: ActionContext) -> Bool {
        c.site.map { $0 == "docs.google.com" } ?? !Self.editors.isDisjoint(with: Words.normalized(c.app))
    }

    private static let runners: Set<String> = ["Script Editor", "Automator", "Shortcuts", "Xcode"]
    private static let coders = runners.union(["Code", "Visual Studio Code", "Cursor", "Windsurf", "Zed", "Nova", "Sublime Text", "BBEdit"])

    private static let movement: Set<String> = ["tab", "esc", "up", "down", "left", "right", "home", "end", "pageup", "pagedown"]
    private static let familiar: Set<String> = [
        "a", "z", "shift+z", "f", "g", "shift+g", "s", "t", "shift+t", "n", "shift+n", "l", "h", "k", "m", "p", "r", "shift+r", "b", "i", "u",
        "[", "]", "shift+[", "shift+]", "{", "}", "+", "shift++", "=", "shift+=", "-", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", ",", "`", "space",
    ]

    private func key(_ combo: KeyCombo, _ c: ActionContext) -> Decision {
        let held = combo.modifiers, isPlain = held.isSubset(of: [.shift]), inText = c.focus?.isText ?? false, unknown: Risk = Self.coders.contains(c.app) ? .command : .unclear
        switch combo.key {
        case "return", "enter": return returnKey(held, c)
        case "q" where held == [.ctrl, .cmd]: return judge(.lock, c)
        case "q" where held.contains(.cmd): return settle(held.contains(.shift) ? .erase : .quit, c)
        case "w" where held.contains(.cmd): return settle(closing(c), c)
        case "v" where held.contains(.cmd): return judge(.paste, c)
        case "c" where held == [.cmd]: return judge(.copy, c)
        case "x" where held == [.cmd]: return cut(c)
        case "delete", "forwarddelete":
            if c.edits(with: combo) { return fill(c.focus, with: "", c, risk: nil) }
            switch c.keyMenu {
            case .item(let path): return choose(path, c)
            case .unread: return settle(.erase, c)
            case .none where inText || c.terminalProgram != nil: return fill(c.focus, with: "", c, risk: nil)
            case .none: return c.selection == nil ? .allow : settle(.erase, c)
            }
        case "o" where held == [.cmd], "down" where held == [.cmd]:
            return isFinder(c) && !inText ? settle(risk(opening: c.opening, c), c) : .allow
        case "d" where held == [.cmd, .shift]: return settle(.send, c)
        case let key where Self.movement.contains(key):
            if c.terminalProgram != nil, key == "tab", held.isEmpty || held == [.shift] { return terminal(c) }
            return held.isSubset(of: [.shift, .opt, .ctrl]) || held == [.cmd] || held == [.cmd, .shift] ? .allow : settle(.unclear, c)
        case let key where isPlain || held == [.ctrl] && c.terminalProgram != nil:
            if c.terminalProgram != nil { return terminal(c) }
            if inText { return fill(c.focus, with: "", c, risk: nil) }
            return key == "space" ? pressFocus(c) : settle(.unclear, c)
        case let key:
            guard held.contains(.cmd), held.isSubset(of: [.cmd, .shift]) else { return settle(unknown, c) }
            if Self.runners.contains(c.app), ["r", "u", "b", "i"].contains(key) { return settle(.command, c) }
            return settle(Self.familiar.contains((held.contains(.shift) ? "shift+" : "") + key) ? nil : unknown, c)
        }
    }

    private static let searchOperators: Set<String> = ["site", "intitle", "allintitle", "inurl", "allinurl", "intext", "allintext", "filetype", "ext", "related", "define"]
    private static let launchers: Set<String> = ["Spotlight", "Raycast", "Alfred", "LaunchBar"]

    private func risk(visiting text: String?, _ c: ActionContext) -> Risk? {
        guard let text else { return .unclear }
        switch Opening(text) {
        case .app?, nil:
            if text.contains(/^\s*\S+:|^\s*[\/~]/) { return .unclear }
            let typed = Website.typed(text)
            return typed.isAddress ? typed.url.map { risk(opening: .website($0), c) } ?? .leak : nil
        case .link(let url)? where Self.searchOperators.contains(url.scheme?.lowercased() ?? ""): return nil
        case let opening: return risk(opening: opening, c)
        }
    }

    private func isAddressBar(_ focus: ActionContext.Target, named label: [String], _ c: ActionContext) -> Bool {
        let isKnown = label.starts(with: ["address", "and", "search"]) || label.starts(with: ["smart", "search"])
        return !focus.isWeb && (isKnown || c.site != nil && c.defaultButton == nil && label.first != "find")
    }

    private func pressFocus(_ c: ActionContext) -> Decision {
        var c = c
        c.target = c.focus
        return press(c, isDouble: false)
    }

    private func returnKey(_ held: Set<KeyCombo.Modifier>, _ c: ActionContext) -> Decision {
        if isSecure(c.focus) { return .ask(.password) }
        if c.terminalProgram != nil { return terminal(c) }
        let button = c.defaultButton.flatMap { risk(pressing: $0, c) }
        guard let focus = c.focus, focus.isText else {
            if c.origin == .ai, c.defaultButton == nil, let focus = c.focus, focus.isWeb, focus.isOnlyABox || focus.role == Snapshot.page { return Self.nothingTakesReturn }
            if let focus = c.focus, !Self.titleRoles.contains(focus.role) || focus.isWeb { return settle(Risk.worst(button, risk(pressing: focus, c)), c) }
            return settle(c.defaultButton != nil ? button : isEditor(c) ? nil : .unclear, c)
        }
        if focus.role == "text area", held == [.shift] || held == [.opt] { return isChat(c) || isEditor(c) ? .allow : settle(.unclear, c) }
        if isMessenger(c), message(focus.value) == .command { return settle(.command, c) }
        if Self.coders.contains(c.app), focus.value?.hasPrefix(">") == true { return settle(.command, c) }
        guard held.isSubset(of: [.shift, .opt]) else { return settle(.send, c) }
        let label = Risk.split(focus.label)
        let isSearch = ["search", "find", "filter"].contains(label.first)
        let sends = isMessenger(c) || !isSearch && !isEditor(c) && label.contains(where: Self.sendingFields.contains)
        if isAddressBar(focus, named: label, c) { return settle(risk(visiting: focus.value, c), c) }
        if let button { return settle(Risk.worst(button, sends ? .send : nil), c) }
        if Self.launchers.contains(c.app) { return settle(.unclear, c) }
        if focus.role == "search field" { return .allow }
        if sends { return settle(.send, c) }
        if isSearch { return .allow }
        if isEditor(c) { return .allow }
        return settle(c.defaultButton == nil ? Risk.worst(.unclear, Risk.of(label: "ok", nearby: focus.nearby, further: focus.further)) : nil, c)
    }
}
