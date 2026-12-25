import Foundation
import SamanthaCore

enum Tools {
    struct Call: Equatable {
        var name = "", arguments = ""
    }

    struct Use {
        let id: String, name: String, input: [String: Any]
    }

    struct Answer: Equatable {
        let id: String, result: String
    }

    enum Turn {
        case user(String, answers: [Answer], screenshot: TurnInput.Screenshot?)
        case assistant(spoken: String, uses: [Use])
    }

    private enum Kind {
        case number, decimal, text, flag
        case choice([String])
    }

    private struct Field {
        let name: String, kind: Kind, about: String
        var isRequired = true
    }

    private struct Tool {
        let name: String, about: String
        var fields: [Field] = []
    }

    private static let control = Field(name: "control", kind: .number, about: "The control's number, from Screen or find")
    private static func point(_ prefix: String = "") -> [Field] {
        [Field(name: prefix + "x", kind: .number, about: "Pixels from the screenshot's left edge"), Field(name: prefix + "y", kind: .number, about: "Pixels from the screenshot's top edge")]
    }

    private static let all: [Tool] = [
        Tool(name: "ask", about: "Ask the user a question, then end your reply.", fields: [Field(name: "question", kind: .text, about: "The question, spoken aloud")]),
        Tool(name: "done", about: "The task is finished.", fields: [Field(name: "summary", kind: .text, about: "Said to the user when you said nothing else. The result in a few words, or the answer when they asked something, like what the message says")]),
        Tool(name: "ignore", about: "What the user said is meant for someone else, not you. Do nothing and say nothing."),
        Tool(name: "resume", about: "Take up again the task that Results says you stopped in the middle of, with what the user just said added to it, then end your reply. Only when what they said is about that task."),
        Tool(name: "look", about: "Get a screenshot of the screen, then end your reply."),
        Tool(name: "find", about: "Search every control in the window and get the ones that match, with numbers you can use.", fields: [Field(name: "words", kind: .text, about: "Words that must all appear in the control's name or value, like message. Search for several controls at once with commas, like to, subject, send")]),
        Tool(name: "press", about: "Press a control.", fields: [control]),
        Tool(name: "type", about: "Write in a field. A one-line field is replaced. In a text area the text goes in at the cursor and what is there stays, so write only what is new. To add a line at the end, call key with cmd+down first and begin the text with a new line. To replace everything there, call key with cmd+a and then type, both in the same reply.", fields: [control, Field(name: "text", kind: .text, about: "What to write")]),
        Tool(name: "select", about: "Choose from a menu or list. When you don't know everything it offers, press it first to see.", fields: [control, Field(name: "option", kind: .text, about: "The option to choose")]),
        Tool(name: "slide", about: "Set a slider to a share of its length, then end your reply. For a time, work out the share from the length shown: 1:30 of 3:40 is 40.9.", fields: [
            control, Field(name: "percent", kind: .decimal, about: "0 to 100, up to one decimal, like 61.4"),
        ]),
        Tool(name: "read", about: "Get the full text of a control or page, then end your reply.", fields: [control]),
        Tool(name: "hover", about: "Move the pointer over a control.", fields: [control]),
        Tool(name: "key", about: "Press keys.", fields: [Field(name: "keys", kind: .text, about: "Like cmd+t, return, esc, tab, space, up or f5. Modifiers: cmd, shift, opt, ctrl")]),
        Tool(name: "scroll", about: "Scroll a control, or the page or list in the window when no control is given, with no need to look or find anything first. Give pixels to jump that far, or pace or percent to glide smoothly. Never drag a scroll bar.", fields: [
            Field(name: "direction", kind: .choice(["up", "down", "left", "right"]), about: "Which way"),
            Field(name: "pixels", kind: .number, about: "How far to jump, like 600", isRequired: false),
            Field(name: "pace", kind: .choice(Glide.Pace.allCases.map(\.rawValue)), about: "Glide at one pace to the end, for slow, smooth, gentle or constant scrolling. The user can say faster, slower, stop or continue as it goes", isRequired: false),
            Field(name: "percent", kind: .decimal, about: "Glide to this place, 0 for the top or left, 50 for the middle, 100 for the end", isRequired: false),
            Field(name: "control", kind: .number, about: "The control's number, to scroll only that control", isRequired: false),
        ]),
        Tool(name: "click", about: "Click a point in the screenshot. Only with a screenshot.", fields: point() + [
            Field(name: "button", kind: .choice(["left", "right", "double"]), about: "left unless needed", isRequired: false),
        ]),
        Tool(name: "drag", about: "Drag between two points in the screenshot.", fields: point("from_") + point("to_")),
        Tool(name: "copy", about: "Copy the selection."),
        Tool(name: "paste", about: "Paste what you copied in this task, or the clipboard when the user asks."),
        Tool(name: "open", about: "Open an app, a web address or a folder.", fields: [Field(name: "target", kind: .text, about: "Like Safari, wikipedia.org or Downloads")]),
        Tool(name: "settings", about: "Open your own Settings window at a pane.", fields: [Field(name: "pane", kind: .choice(SettingsPane.allCases.map(\.rawValue)), about: "The pane")]),
        Tool(name: "menu", about: "Choose from the menu bar.", fields: [Field(name: "path", kind: .text, about: "Like File > Export")]),
        Tool(name: "window", about: "Arrange a window.", fields: [
            Field(name: "app", kind: .text, about: "The app"), Field(name: "placement", kind: .choice(Action.Placement.allCases.map(\.rawValue)), about: "full fills the space beside the Dock. fullscreen is macOS's full screen, like for a film, and windowed leaves it. For a video in a browser, press its player's button instead"),
        ]),
        Tool(name: "wait", about: "Wait.", fields: [Field(name: "milliseconds", kind: .number, about: "Up to 10000")]),
        Tool(name: "write", about: "Put a message in another app's input, like an AI, an editor or a chat app.", fields: [
            Field(name: "app", kind: .text, about: "The app"), Field(name: "text", kind: .text, about: "The message"),
            Field(name: "send", kind: .flag, about: "true only if the user told you to send it in this request"),
        ]),
        Tool(name: "point", about: "Show the user a control without pressing it.", fields: [control, Field(name: "label", kind: .text, about: "A short label")]),
        Tool(name: "circle", about: "Draw a circle on the screen.", fields: point() + [Field(name: "radius", kind: .number, about: "In pixels")]),
        Tool(name: "arrow", about: "Draw an arrow on the screen.", fields: point("from_") + point("to_")),
        Tool(name: "clear", about: "Remove your drawings."),
        Tool(name: "history", about: "Look up what the user and you said and did between two local times, oldest first, then end your reply.", fields: [
            Field(name: "from", kind: .text, about: "Start, like 2026-03-02 from the start of that day, or 2026-03-02T09:00. For days, like yesterday or the last few days, give dates without times"),
            Field(name: "to", kind: .text, about: "End, like 2026-03-02 for the whole day or 2026-03-02T18:00"),
            Field(name: "search", kind: .text, about: "Words that must all appear, like Amy. Leave out to get everything in that time", isRequired: false),
        ]),
        Tool(name: "until", about: "Work out how long it is until a local time, or how long ago it was, then end your reply.", fields: [
            Field(name: "time", kind: .text, about: "Like 2026-03-02T18:00, or 2026-03-02 for a day"),
        ]),
        Tool(name: "face", about: "Fill this Mac's screen with yourself, Face to Face, or give the user their own screen back.", fields: [
            Field(name: "show", kind: .choice(FaceWish.forTheAI.map(\.rawValue)), about: "yourself when they want to see you now, in any words. their-screen when you are Face to Face and they want you to hide, move away or give their own screen or windows back"),
        ]),
        Tool(name: "cover", about: "Cover every screen of this Mac, so that nobody sees or uses it while the user is away. Call it when they want the screen covered, hidden or blocked from view, and when they say they are leaving this Mac now, even if they ask for nothing. Face to Face doesn't keep anyone from seeing or using it. When they want you yourself out of the way, that is face."),
        Tool(name: "lock", about: "Lock this Mac, so that its password is needed again. Only when the user asks for this Mac, its screen or the computer to be locked. When they only say they are leaving, or want the screen covered or hidden, that is cover. Not for a note, a file, a door, an app's own lock or the rotation of a screen. It ends what you do, so call it last."),
        Tool(name: "learn", about: "Remember how this user wants something done, when they teach or correct you. Never for what one of your settings does, like asking before every action.", fields: [
            Field(name: "when", kind: .text, about: "What the user says, like text Amy or my list"),
            Field(name: "how", kind: .text, about: "What to do, like use WhatsApp, or the Shopping note in Notes"),
        ]),
        Tool(name: "goal", about: "Keep the user's goal and what is left, when a task takes more than one step or one request. Call it again as steps get done, and with nothing left when it is finished.", fields: [
            Field(name: "goal", kind: .text, about: "What the user wants in the end, like send Amy the report"),
            Field(name: "left", kind: .text, about: "What is still to do, like press Send. Empty when it is finished"),
        ]),
    ]

    private static let run = Tool(name: "run", about: "Run a shell command on this Mac and get what it prints. The user is asked first.", fields: [Field(name: "command", kind: .text, about: "The command")])

    private static func offered(_ tools: Toolset) -> [Tool] { all + (tools == .macAndShell ? [run] : []) }

    private static func schema(_ tool: Tool) -> [String: Any] {
        var properties: [String: Any] = [:]
        for field in tool.fields {
            var property: [String: Any] = ["description": field.about]
            switch field.kind {
            case .number: property["type"] = "integer"
            case .decimal: property["type"] = "number"
            case .text: property["type"] = "string"
            case .flag: property["type"] = "boolean"
            case .choice(let options): (property["type"], property["enum"]) = ("string", options)
            }
            properties[field.name] = property
        }
        return ["type": "object", "properties": properties, "required": tool.fields.filter(\.isRequired).map(\.name), "additionalProperties": false]
    }

    static func compatible(_ tools: Toolset) -> [[String: Any]] {
        offered(tools).map { ["type": "function", "function": ["name": $0.name, "description": $0.about, "parameters": schema($0)]] }
    }

    static func openAI(_ tools: Toolset) -> [[String: Any]] {
        offered(tools).map { ["type": "function", "name": $0.name, "description": $0.about, "parameters": schema($0), "strict": false] }
    }

    static func anthropic(_ tools: Toolset) -> [[String: Any]] {
        offered(tools).map { ["name": $0.name, "description": $0.about, "input_schema": schema($0), "eager_input_streaming": true] }
    }

    static func json(_ value: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    static func action(_ call: Call) -> Result<Action, CommandParser.Refusal> {
        let given = (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8))) as? [String: Any]
        let shown = given.map(json) ?? String(call.arguments.split(whereSeparator: \.isNewline).joined(separator: " ").prefix(300))
        let line = shown.isEmpty ? call.name : "\(call.name) \(shown)"
        guard let tool = (all + [run]).first(where: { $0.name == call.name }) else {
            return .failure(.init(line: line, reason: "there is no tool called \(call.name)"))
        }
        if let action = built(call.name, given ?? [:]), case .success(let checked) = CommandParser.parse(action.line) { return .success(checked) }
        let needs = tool.fields.filter(\.isRequired).map { "\($0.name): \($0.about)" }
        return .failure(.init(line: line, reason: "\(tool.name) needs \(needs.joined(separator: "; "))"))
    }

    private static func built(_ name: String, _ given: [String: Any]) -> Action? {
        func number(_ name: String) -> Int? { (given[name] as? NSNumber).map(\.intValue) ?? (given[name] as? String).flatMap { Int($0) } }
        func decimal(_ name: String) -> Double? { (given[name] as? NSNumber).map(\.doubleValue) ?? (given[name] as? String).flatMap { Double($0) } }
        func text(_ name: String) -> String? { given[name] as? String }
        return switch name {
        case "ask": text("question").map(Action.ask)
        case "done": text("summary").map(Action.done)
        case "look": .look
        case "ignore": .ignore
        case "resume": .resume
        case "copy": .copy
        case "paste": .paste
        case "clear": .clear
        case "cover": .cover
        case "lock": .lock
        case "press": number("control").map { .press(control: $0) }
        case "type": number("control").flatMap { control in text("text").map { .type(control: control, text: $0) } }
        case "select": number("control").flatMap { control in text("option").map { .select(control: control, option: $0) } }
        case "slide": number("control").flatMap { control in decimal("percent").map { .slide(control: control, percent: $0) } }
        case "read": number("control").map(Action.read)
        case "hover": number("control").map(Action.hover)
        case "key": text("keys").flatMap { KeyCombo($0) }.map(Action.key)
        case "scroll":
            text("direction").flatMap(Action.Direction.init).flatMap { direction in
                let speed = text("pace").map(Glide.speed), goal = decimal("percent")
                return speed == nil && goal == nil ? number("pixels").map { .scroll(control: number("control"), direction, pixels: $0) } : .glide(control: number("control"), Glide(direction, speed: speed, goal: goal))
            }
        case "click":
            number("x").flatMap { x in number("y").map { .click(x: x, y: $0, text("button").flatMap(Action.Click.init) ?? .left) } }
        case "drag", "arrow":
            [number("from_x"), number("from_y"), number("to_x"), number("to_y")].allSatisfy { $0 != nil }
                ? (name == "drag" ? Action.drag(fromX: number("from_x")!, fromY: number("from_y")!, toX: number("to_x")!, toY: number("to_y")!)
                    : Action.arrow(fromX: number("from_x")!, fromY: number("from_y")!, toX: number("to_x")!, toY: number("to_y")!))
                : nil
        case "open": text("target").map(Action.open)
        case "settings": .settings(text("pane").flatMap(SettingsPane.init(named:)))
        case "menu": text("path").map { .menu($0.split(separator: ">").map { $0.trimmingCharacters(in: .whitespaces) }) }
        case "window": text("app").flatMap { app in text("placement").flatMap(Action.Placement.init).map { .window(app: app, $0) } }
        case "wait": number("milliseconds").map { .wait(milliseconds: $0) }
        case "write": text("app").flatMap { app in text("text").map { .write(app: app, text: $0, send: given["send"] as? Bool ?? false) } }
        case "point": number("control").flatMap { control in text("label").map { .point(control: control, label: $0) } }
        case "circle": number("x").flatMap { x in number("y").flatMap { y in number("radius").map { .circle(x: x, y: y, radius: $0) } } }
        case "run": text("command").map(Action.run)
        case "learn": text("when").flatMap { when in text("how").map { .learn(when: when, how: $0) } }
        case "history": text("from").flatMap { from in text("to").map { .history(from: from, to: $0, search: text("search") ?? "") } }
        case "until": text("time").map(Action.until)
        case "face": text("show").flatMap(FaceWish.init).map(Action.face)
        case "find": text("words").map(Action.find)
        case "goal": text("goal").map { .goal($0, left: text("left") ?? "") }
        default: nil
        }
    }

    private static func use(for action: Action) -> (name: String, input: [String: Any])? {
        switch action {
        case .say, .unlock: nil
        case .ask(let question): ("ask", ["question": question])
        case .done(let summary): ("done", ["summary": summary])
        case .look: ("look", [:])
        case .ignore: ("ignore", [:])
        case .resume: ("resume", [:])
        case .copy: ("copy", [:])
        case .paste: ("paste", [:])
        case .clear: ("clear", [:])
        case .cover: ("cover", [:])
        case .lock: ("lock", [:])
        case .press(let control, _): ("press", ["control": control ?? 0])
        case .type(let control, let text): ("type", ["control": control ?? 0, "text": text])
        case .select(let control, let option): ("select", ["control": control, "option": option])
        case .slide(let control, let percent): ("slide", ["control": control, "percent": percent])
        case .read(let control): ("read", ["control": control])
        case .hover(let control): ("hover", ["control": control])
        case .key(let combo): ("key", ["keys": combo.text])
        case .scroll(let control, let direction, let pixels):
            ("scroll", ["direction": direction.rawValue, "pixels": pixels].merging(control.map { ["control": $0] } ?? [:]) { $1 })
        case .glide(let control, let glide):
            ("scroll", ["direction": glide.direction.rawValue].merging(control.map { ["control": $0] } ?? [:]) { $1 }
                .merging(glide.speed.map { _ in ["pace": glide.pace.rawValue] } ?? [:]) { $1 }.merging(glide.goal.map { ["percent": $0] } ?? [:]) { $1 })
        case .click(let x, let y, let kind): ("click", ["x": x, "y": y, "button": kind.rawValue])
        case .drag(let x, let y, let toX, let toY): ("drag", ["from_x": x, "from_y": y, "to_x": toX, "to_y": toY])
        case .arrow(let x, let y, let toX, let toY): ("arrow", ["from_x": x, "from_y": y, "to_x": toX, "to_y": toY])
        case .open(let target): ("open", ["target": target])
        case .settings(let pane): ("settings", pane.map { ["pane": $0.rawValue] } ?? [:])
        case .menu(let path): ("menu", ["path": path.joined(separator: " > ")])
        case .window(let app, let placement): ("window", ["app": app, "placement": placement.rawValue])
        case .wait(let milliseconds): ("wait", ["milliseconds": milliseconds])
        case .write(let app, let text, let send): ("write", ["app": app, "text": text, "send": send])
        case .point(let control, let label): ("point", ["control": control, "label": label])
        case .circle(let x, let y, let radius): ("circle", ["x": x, "y": y, "radius": radius])
        case .run(let command): ("run", ["command": command])
        case .learn(let when, let how): ("learn", ["when": when, "how": how])
        case .until(let time): ("until", ["time": time])
        case .face(let wish): ("face", ["show": wish.rawValue])
        case .find(let words): ("find", ["words": words])
        case .goal(let goal, let left): ("goal", ["goal": goal, "left": left])
        case .history(let from, let to, let search): ("history", ["from": from, "to": to].merging(search.isEmpty ? [:] : ["search": search]) { $1 })
        }
    }

    private static func use(forRefused line: String) -> (name: String, input: [String: Any])? {
        let name = String(line.prefix { $0 != " " })
        guard (all + [run]).contains(where: { $0.name == name }) else { return nil }
        return (name, (try? JSONSerialization.jsonObject(with: Data(line.dropFirst(name.count).utf8))) as? [String: Any] ?? [:])
    }

    static func turns(_ input: TurnInput) -> [Turn] {
        input.tools.map { turns(input.history + [input.now], offering: $0) } ?? plain(input.history + [input.now])
    }

    private static func plain(_ messages: [TurnInput.Message]) -> [Turn] {
        messages.map { $0.role == .user ? .user($0.text, answers: [], screenshot: $0.screenshot) : .assistant(spoken: $0.text, uses: []) }
    }

    static func turns(_ messages: [TurnInput.Message], offering tools: Toolset) -> [Turn] {
        let names = Set(offered(tools).map(\.name))
        var turns: [Turn] = [], waiting: [(id: String, line: String)] = []
        for (index, message) in messages.enumerated() {
            guard message.role == .assistant else {
                let (rest, answers) = answered(waiting, in: message.text)
                turns.append(.user(rest, answers: answers, screenshot: message.screenshot))
                waiting = []
                continue
            }
            var spoken: [String] = [], uses: [Use] = []
            for line in message.text.split(separator: "\n").map(String.init) {
                let parsed = CommandParser.parse(line)
                if case .success(.say(let words)) = parsed {
                    spoken.append(words)
                    continue
                }
                let found = switch parsed {
                case .success(let action): use(for: action)
                case .failure: use(forRefused: line)
                }
                guard let (name, input) = found, names.contains(name) else { continue }
                let id = "call_\(index)_\(uses.count)"
                uses.append(Use(id: id, name: name, input: input))
                waiting.append((id, line))
            }
            if !spoken.isEmpty || !uses.isEmpty { turns.append(.assistant(spoken: spoken.joined(separator: " "), uses: uses)) }
        }
        return turns
    }

    private static func answered(_ calls: [(id: String, line: String)], in text: String) -> (String, [Answer]) {
        guard !calls.isEmpty else { return (text, []) }
        var open = calls, found: [String: [String]] = [:], kept: [String] = [], rest = text, current: String?
        if let said = text.range(of: "\n\nUser said\n", options: .backwards),
            let header = text[..<said.lowerBound].range(of: "\n\nResults\n", options: .backwards)
        {
            for result in text[header.upperBound..<said.lowerBound].split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
                if let index = open.firstIndex(where: { result.hasPrefix(Snapshot.called($0.line) + ":") }) {
                    let call = open.remove(at: index)
                    current = call.id
                    found[call.id] = [String(result.dropFirst(Snapshot.called(call.line).count + 1).drop { $0 == " " })]
                } else if let current, result.hasPrefix("  ") {
                    found[current]?.append(String(result.dropFirst(2)))
                } else {
                    current = nil
                    kept.append(result)
                }
            }
            rest = String(text[..<header.lowerBound]) + (kept.isEmpty ? "" : "\n\nResults\n" + kept.joined(separator: "\n")) + String(text[said.lowerBound...])
        }
        let answers = calls.map { call in
            Answer(id: call.id, result: found[call.id].map { $0.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) } ?? "done")
        }
        return (rest, answers)
    }

    struct Reply {
        let usesTools: Bool
        private var isSpeaking = false

        init(usesTools: Bool) { self.usesTools = usesTools }

        mutating func speak(_ words: String) -> [BrainEvent] {
            guard usesTools else { return [.text(words)] }
            let said = isSpeaking ? words : String(words.drop { $0.isWhitespace })
            guard !said.isEmpty else { return [] }
            defer { isSpeaking = true }
            return [.text((isSpeaking ? "" : "say \"") + Snapshot.quote(said, .max).dropFirst().dropLast())]
        }

        mutating func pause() -> [BrainEvent] {
            defer { isSpeaking = false }
            return isSpeaking ? [.text("\"\n")] : []
        }

        mutating func act(_ call: Call) -> [BrainEvent] {
            switch Tools.action(call) {
            case .success(let action): pause() + [.text(action.line + "\n")]
            case .failure(let refusal): pause() + [.refused(refusal)]
            }
        }
    }
}
