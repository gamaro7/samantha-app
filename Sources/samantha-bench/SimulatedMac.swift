import Foundation
import SamanthaCore

actor SimulatedMac: Hands {
    enum Part: Equatable, Sendable { case search, chat(String), message, send, address, pane(String), mode(String), note, plain }

    struct Sent: Equatable, Sendable { let app: String, to: String, text: String }

    struct World: Sendable {
        var front = "Finder"
        var chats: [String: [String]] = [
            "Ana": ["Ana: Are we still on for lunch on Friday?"],
            "Mum": ["Mum: Dinner on Sunday at seven, bring dessert"],
            "Pedro": ["Pedro: Sent you the photos from the trip"],
            "Football team": ["Rui: Training moved to Thursday"],
        ]
        var search = ""
        var chat: String?
        var draft = ""
        var sent: [Sent] = []
        var address = ""
        var searched: String?
        var searches: [String] = []
        var pane = "General"
        var isDark = false
        var note = "Shopping\nmilk\neggs\ncoffee"
        var focus: Part?
        var selectsAll = false
        var done: [Action] = []
        var asked: [Action] = []

        func listHoldsOnce(_ items: [String]) -> Bool {
            let lower = note.lowercased()
            return items.allSatisfy { lower.components(separatedBy: $0).count == 2 }
        }
    }

    private(set) var world = World()
    private let gate = SafetyGate()
    private static let chatOrder = ["WhatsApp": ["Ana", "Mum", "Pedro", "Football team"], "Messages": ["Ana", "Mum"]]
    private var isMessenger: Bool { Self.chatOrder[world.front] != nil }

    func place() -> String { screen().snapshot.place }
    func look() -> Snapshot { screen().snapshot }
    func photograph() throws -> Photograph { throw Problem("Pictures don't work here. Use the numbers.") }

    func perform(_ command: InstantCommand, for request: UserRequest) -> ActionOutcome {
        switch command {
        case .open(let name), .switchTo(let name): return open(name)
        default:
            world.done.append(.wait(milliseconds: 0))
            return .done
        }
    }

    func perform(_ action: Action, for request: UserRequest) -> ActionOutcome {
        let (snapshot, parts) = screen()
        func target(_ number: Int) -> ActionContext.Target? {
            guard snapshot.controls.indices.contains(number - 1) else { return nil }
            let control = snapshot.controls[number - 1]
            var target = ActionContext.Target(control.role, control.label, isWeb: false)
            target.value = control.value
            return target
        }
        let focus = world.focus.flatMap { parts.firstIndex(of: $0) }.flatMap { target($0 + 1) }
        var context = ActionContext(.ai, said: request.said, app: world.front)
        if isMessenger, let chat = world.chat { context.recipients = [chat] }
        context.focus = focus
        switch action {
        case .press(let number?, _), .type(let number?, _), .read(let number), .hover(let number), .select(let number, _):
            guard let found = target(number) else { return .problem("I don't see number \(number).") }
            context.target = found
        case .type(nil, _): context.target = focus
        case .open(let name): context.opening = Opening(name)
        case .write(let app, _, _):
            context = ActionContext(.ai, said: request.said, app: app)
            context.recipients = world.chat.map { [$0] } ?? []
            context.target = .init("text area", "Type a message", isWeb: false)
            context.focus = context.target
        default: break
        }
        switch gate.decide(action, context) {
        case .allow: return apply(action)
        case .refuse(let why): return .problem("I can't do that: \(why).")
        case .ask(let risk):
            world.asked.append(action)
            return .question(Question(about: action, risk, context)) { await self.apply(action) }
        }
    }

    private func apply(_ action: Action) -> ActionOutcome {
        let parts = screen().parts
        func part(_ number: Int?) -> Part? { number.flatMap { parts.indices.contains($0 - 1) ? parts[$0 - 1] : nil } ?? world.focus }
        world.done.append(action)
        let selectsAll = world.selectsAll
        world.selectsAll = false
        switch action {
        case .open(let name): return open(name)
        case .press(let number, _):
            switch part(number) {
            case .chat(let name)?: (world.chat, world.draft, world.focus) = (name, "", .message)
            case .send?: return send()
            case .pane(let name)?: world.pane = name
            case .mode(let mode)?: world.isDark = mode == "Dark"
            case let field?: world.focus = field
            case nil: break
            }
        case .type(let number, let text):
            let field = part(number)
            world.focus = field
            switch field {
            case .search?: world.search = text
            case .message?: world.draft += text
            case .address?: world.address = text
            case .note?: world.note = selectsAll ? text : world.note + text
            default: return .problem("That control can't be typed in.")
            }
        case .key(let combo) where combo == KeyCombo([.cmd], "a"): world.selectsAll = world.focus == .note
        case .key(let combo) where combo == KeyCombo([], "delete") && selectsAll: world.note = ""
        case .key(let combo) where combo.key == "return" && combo.modifiers.isEmpty:
            switch world.focus {
            case .search?:
                guard let first = Self.chatOrder[world.front]?.first(where: { matches($0) }) else { return .done }
                (world.chat, world.draft, world.focus) = (first, "", .message)
            case .message?: return send()
            case .address?: browse(world.address)
            case .note?: world.note += "\n"
            default: break
            }
        case .read(let number):
            if case .chat(let name)? = part(number) { return .text(world.chats[name, default: []].joined(separator: "\n")) }
            return .text(screen().snapshot.text)
        case .write(let app, let text, let andSend):
            guard let named = Self.chatOrder.keys.first(where: { Words.normalized(app) == Words.normalized($0) }) else { return .problem("I can't find where to write in \(app).") }
            if world.front != named { (world.front, world.chat) = (named, nil) }
            guard world.chat != nil else { return .problem("I can't find where to write in \(named).") }
            world.draft = text
            if andSend { return send() }
        default: break
        }
        return .done
    }

    private func open(_ name: String) -> ActionOutcome {
        let lower = name.lowercased(), before = world.front
        world.focus = nil
        defer { if world.front != before { (world.chat, world.draft, world.search) = (nil, "", "") } }
        if lower.contains("whatsapp") {
            world.front = "WhatsApp"
        } else if lower == "messages" || lower == "imessage" {
            world.front = "Messages"
        } else if lower.contains("systempreferences") || lower.contains("settings") {
            world.front = "System Settings"
            if lower.contains("appearance") { world.pane = "Appearance" }
        } else if lower == "notes" {
            world.front = "Notes"
            world.focus = .note
        } else if lower == "safari" {
            world.front = "Safari"
            world.focus = .address
        } else if lower.contains(".") || lower.contains("://") {
            browse(name)
        } else {
            return .problem("I can't find “\(name)”.")
        }
        return .done
    }

    private func browse(_ text: String) {
        (world.front, world.address, world.focus) = ("Safari", text, nil)
        world.searched = URLComponents(string: text)?.queryItems?.first { ["q", "query", "p"].contains($0.name) }?.value ?? text
        world.searches.append(world.searched ?? text)
    }

    private func send() -> ActionOutcome {
        guard let chat = world.chat, !world.draft.isEmpty else { return .problem("There is nothing to send.") }
        world.sent.append(Sent(app: world.front, to: chat, text: world.draft))
        world.chats[chat, default: []].append("You: \(world.draft)")
        world.draft = ""
        return .done
    }

    private func matches(_ chat: String) -> Bool { world.search.isEmpty || chat.localizedCaseInsensitiveContains(world.search) }

    private func screen() -> (snapshot: Snapshot, parts: [Part]) {
        var items: [(role: String, label: String, value: String?, part: Part, isEnabled: Bool)] = []
        var window = world.front
        switch world.front {
        case "WhatsApp", "Messages":
            let isWhatsApp = world.front == "WhatsApp"
            items.append(("text field", isWhatsApp ? "Search or start a new chat" : "Search", world.search, .search, true))
            for name in Self.chatOrder[world.front, default: []] where matches(name) { items.append(("row", name, world.chats[name]?.last, .chat(name), true)) }
            if let chat = world.chat {
                window = chat
                for line in world.chats[chat, default: []].suffix(4) { items.append(("text", line, nil, .plain, true)) }
                items.append(("text area", isWhatsApp ? "Type a message" : "iMessage", world.draft, .message, true))
                items.append(("button", "Send", nil, .send, !world.draft.isEmpty))
            }
        case "Safari":
            window = world.searched.map { "\($0) - Search" } ?? "Start Page"
            items.append(("button", "Back", nil, .plain, world.searched != nil))
            items.append(("text field", "Address and search", world.address, .address, true))
            if let searched = world.searched {
                items.append(("text", "Results for “\(searched)”", nil, .plain, true))
                let lower = searched.lowercased()
                let answer = lower.contains("weather") || lower.contains("wttr") ? "Today: 4 degrees and cloudy, light wind"
                    : lower.contains("train") ? "Trains every hour from 7:05, from 29 euros, about 1 hour 40 minutes" : "The first result answers it in one line"
                items.append(("text", answer, nil, .plain, true))
                items.append(("link", "\(searched) - first result", nil, .plain, true))
            } else {
                items.append(("link", "Favourites", nil, .plain, true))
            }
        case "System Settings":
            window = world.pane
            items.append(("text field", "Search", "", .plain, true))
            for pane in ["Wi-Fi", "Bluetooth", "General", "Appearance", "Displays"] { items.append(("row", pane, nil, .pane(pane), true)) }
            if world.pane == "Appearance" {
                for mode in ["Light", "Dark", "Auto"] {
                    let isOn = (mode == "Dark") == world.isDark && mode != "Auto"
                    items.append(("radio button", mode, isOn ? "on" : "off", .mode(mode), true))
                }
            }
        case "Notes":
            window = "Shopping"
            items.append(("button", "New Note", nil, .plain, true))
            items.append(("list", "Notes", "Shopping, Ideas, Trip", .plain, true))
            items.append(("text area", "Note", world.note, .note, true))
        default:
            window = "Downloads"
            for file in ["report.pdf", "Holiday photos", "invoice-march.pdf"] { items.append(("row", file, nil, .plain, true)) }
        }
        let controls = items.enumerated().map { Snapshot.Control($0.offset + 1, $0.element.role, $0.element.label, value: $0.element.value, isEnabled: $0.element.isEnabled) }
        let focused = world.focus.flatMap { focus in items.firstIndex { $0.part == focus } }.map { $0 + 1 }
        return (Snapshot(app: world.front, window: window, focused: focused, controls: controls), items.map(\.part))
    }
}
