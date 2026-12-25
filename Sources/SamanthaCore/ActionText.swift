import Foundation

extension Action {
    public static func percent(_ value: Double) -> String {
        let shown = String(format: "%.1f", value)
        return (shown.hasSuffix(".0") ? String(shown.dropLast(2)) : shown) + "%"
    }

    public var line: String {
        func quote(_ text: String) -> String { Snapshot.quote(text, .max) }
        func number(_ control: Int?) -> String { control.map { "#\($0) " } ?? "" }
        return switch self {
        case .press(let control, let kind): "press #\(control ?? 0)" + (kind == .left ? "" : " \(kind.rawValue)")
        case .click(let x, let y, let kind): "click \(x) \(y)" + (kind == .left ? "" : " \(kind.rawValue)")
        case .type(let control, let text): "type \(number(control))\(quote(text))"
        case .key(let combo): "key \(combo.text)"
        case .scroll(let control, let direction, let pixels): "scroll \(number(control))\(direction.rawValue) \(pixels)"
        case .glide(let control, let glide):
            "glide \(number(control))\(glide.direction.rawValue)" + (glide.speed.map { " \($0)" } ?? "") + (glide.goal.map { " to \(Action.percent($0))" } ?? "")
        case .drag(let x, let y, let toX, let toY): "drag \(x) \(y) \(toX) \(toY)"
        case .hover(let control): "hover #\(control)"
        case .select(let control, let option): "select #\(control) \(quote(option))"
        case .slide(let control, let percent): "slide #\(control) to \(Action.percent(percent))"
        case .read(let control): "read #\(control)"
        case .copy: "copy"
        case .paste: "paste"
        case .open(let name): "open \(quote(name))"
        case .settings(let pane): "settings" + (pane.map { " \(quote($0.rawValue))" } ?? "")
        case .menu(let path): "menu \(quote(path.joined(separator: " > ")))"
        case .window(let app, let place): "window \(quote(app)) \(place.rawValue)"
        case .wait(let time): "wait \(time)"
        case .write(let app, let text, let send): "write \(quote(app)) \(quote(text))" + (send ? " send" : "")
        case .look: "look"
        case .say(let text): "say \(quote(text))"
        case .ask(let text): "ask \(quote(text))"
        case .done(let text): "done \(quote(text))"
        case .ignore: "ignore"
        case .resume: "resume"
        case .point(let control, let label): "point #\(control) \(quote(label))"
        case .circle(let x, let y, let radius): "circle \(x) \(y) \(radius)"
        case .arrow(let x, let y, let toX, let toY): "arrow \(x) \(y) \(toX) \(toY)"
        case .clear: "clear"
        case .run(let command): "run \(quote(command))"
        case .history(let from, let to, let search): "history \(from) \(to)" + (search.isEmpty ? "" : " \(quote(search))")
        case .until(let time): "until \(time)"
        case .face(let wish): "face \(wish.rawValue)"
        case .learn(let when, let how): "learn \(quote(when)) \(quote(how))"
        case .find(let words): "find \(quote(words))"
        case .goal(let goal, let left): "goal \(quote(goal)) \(quote(left))"
        case .cover: "cover"
        case .lock: "lock"
        case .unlock: "unlock"
        }
    }

    public var control: Int? {
        switch self {
        case .press(let control, _), .type(let control, _), .scroll(let control, _, _), .glide(let control, _): control
        case .hover(let control), .select(let control, _), .slide(let control, _), .read(let control), .point(let control, _): control
        default: nil
        }
    }

    public func isOnlyRenumbered(from other: Action) -> Bool {
        guard let control, let was = other.control else { return false }
        return line.replacing("#\(control)", with: "#", maxReplacements: 1) == other.line.replacing("#\(was)", with: "#", maxReplacements: 1)
    }

    public var glide: Glide? { if case .glide(_, let glide) = self { glide } else { nil } }

    public var isSpoken: Bool {
        switch self {
        case .say, .ask, .done: true
        default: false
        }
    }

    public func repeats(_ earlier: Action, on screen: Snapshot?) -> Bool {
        func near(_ x: Int, _ y: Int, _ spot: Snapshot.Control.Spot?) -> Bool { spot.map { abs(x - $0.x) <= 24 && abs(y - $0.y) <= 24 } == true }
        guard acts else { return false }
        switch (self, earlier) {
        case (.key, _): return false
        case let (.click(x, y, kind), .click(earlierX, earlierY, earlierKind)): return kind == earlierKind && near(x, y, .init(x: earlierX, y: earlierY))
        case let (.click(x, y, .left), .press(control?, .left)), let (.press(control?, .left), .click(x, y, .left)):
            return near(x, y, screen?.controls.first { $0.number == control }?.at)
        default: return line == earlier.line
        }
    }

    public var mayChangeScreen: Bool { acts && self != .copy }

    public var isByPosition: Bool {
        switch self {
        case .click, .drag, .circle, .arrow: true
        default: false
        }
    }

    public func doing(on screen: Snapshot?) -> String { words(on: screen).now }

    public func did(on screen: Snapshot?) -> String {
        let past = words(on: screen).past
        switch self {
        case .open, .settings, .cover, .lock, .window, .write, .run, .wait, .look, .history, .until, .face, .learn, .say, .ask, .done, .ignore, .resume, .clear, .circle, .arrow: return past
        default: return screen.map { $0.app.isEmpty ? past : "\(past) in \($0.app)" } ?? past
        }
    }

    private func words(on screen: Snapshot?) -> (now: String, past: String) {
        func name(_ control: Int?) -> String {
            let label = control.flatMap { number in screen?.controls.first { $0.number == number } }.map { $0.label.isEmpty ? "a \($0.role)" : $0.label }
            return label.map { $0.cut(to: 40) } ?? "a control"
        }
        func both(_ now: String, _ past: String, _ object: String = "") -> (now: String, past: String) {
            object.isEmpty ? (now, past) : ("\(now) \(object)", "\(past) \(object)")
        }
        return switch self {
        case .press(let control, _): both("Pressing", "Pressed", name(control))
        case .click: both("Clicking", "Clicked")
        case .type(let control?, _): both("Typing in", "Typed in", name(control))
        case .type: both("Typing", "Typed")
        case .key(let combo): both("Pressing", "Pressed", combo.text)
        case .scroll(_, let direction, _): both("Scrolling", "Scrolled", direction.rawValue)
        case .glide(_, let glide): both("Scrolling", "Scrolled", glide.goal.map { "to \(Action.percent($0))" } ?? glide.direction.rawValue + (["", " slowly", " fast"][glide.pace == .steady ? 0 : glide.pace == .slow ? 1 : 2]))
        case .drag: both("Dragging", "Dragged")
        case .hover(let control): both("Pointing at", "Pointed at", name(control))
        case .select(_, let option): both("Choosing", "Chose", option)
        case .slide(let control, let percent): both("Setting", "Set", "\(name(control)) to \(Action.percent(percent))")
        case .read: both("Reading", "Read the screen")
        case .look: both("Looking", "Looked at the screen")
        case .find(let words): both("Looking for", "Looked for", "“\(words.cut(to: 40))”")
        case .goal: both("Noting the goal", "Noted the goal")
        case .copy: both("Copying", "Copied")
        case .paste: both("Pasting", "Pasted")
        case .open(let name): both("Opening", "Opened", name)
        case .settings(let pane): both("Opening", "Opened", "my settings" + (pane.map { ", \($0.rawValue)" } ?? ""))
        case .menu(let path): both("Choosing", "Chose", path.last ?? "")
        case .window(let app, _): both("Arranging", "Arranged", app)
        case .wait: both("Waiting a moment", "Waited a moment")
        case .write(let app, _, _): both("Writing in", "Wrote in", app)
        case .run: both("Running a command", "Ran a command")
        case .cover: both("Covering", "Covered", "the screen")
        case .lock: both("Locking", "Locked", "this Mac")
        case .unlock: both("Unlocking", "Unlocked", "this Mac")
        case .point(_, let label): both("Showing you", "Showed you", "“\(label.cut(to: 80))”")
        case .circle: both("Circling", "Circled")
        case .arrow: both("Drawing an arrow", "Drew an arrow")
        case .clear: both("Clearing the marks", "Cleared the marks")
        case .history: both("Looking back", "Looked back")
        case .until: both("Working out the time", "Worked out the time")
        case .face(let wish): both("Showing", "Showed", wish == .show ? "myself" : "you your screen")
        case .learn(let when, _): both("Learning", "Learned", "“\(when.cut(to: 40))”")
        case .say, .ask, .done, .ignore, .resume: both("Working on it", "Worked on it")
        }
    }
}

extension KeyCombo {
    public var text: String { (Modifier.allCases.filter(modifiers.contains).map(\.rawValue) + [key]).joined(separator: "+") }
}
