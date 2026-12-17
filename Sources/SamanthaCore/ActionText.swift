import Foundation

extension Action {
    /// The line an AI would write for this.
    public var line: String {
        func quote(_ text: String) -> String { Snapshot.quote(text, .max) }
        func number(_ control: Int?) -> String { control.map { "#\($0) " } ?? "" }
        return switch self {
        case .press(let control, let kind): "press #\(control ?? 0)" + (kind == .left ? "" : " \(kind.rawValue)")
        case .click(let x, let y, let kind): "click \(x) \(y)" + (kind == .left ? "" : " \(kind.rawValue)")
        case .type(let control, let text): "type \(number(control))\(quote(text))"
        case .key(let combo): "key \(combo.text)"
        case .scroll(let control, let direction, let pixels): "scroll \(number(control))\(direction.rawValue) \(pixels)"
        case .drag(let x, let y, let toX, let toY): "drag \(x) \(y) \(toX) \(toY)"
        case .hover(let control): "hover #\(control)"
        case .select(let control, let option): "select #\(control) \(quote(option))"
        case .read(let control): "read #\(control)"
        case .copy: "copy"
        case .paste: "paste"
        case .open(let name): "open \(quote(name))"
        case .menu(let path): "menu \(quote(path.joined(separator: " > ")))"
        case .window(let app, let place): "window \(quote(app)) \(place.rawValue)"
        case .wait(let time): "wait \(time)"
        case .write(let app, let text, let send): "write \(quote(app)) \(quote(text))" + (send ? " send" : "")
        case .look: "look"
        case .say(let text): "say \(quote(text))"
        case .ask(let text): "ask \(quote(text))"
        case .done(let text): "done \(quote(text))"
        case .point(let control, let label): "point #\(control) \(quote(label))"
        case .circle(let x, let y, let radius): "circle \(x) \(y) \(radius)"
        case .arrow(let x, let y, let toX, let toY): "arrow \(x) \(y) \(toX) \(toY)"
        case .clear: "clear"
        case .run(let command): "run \(quote(command))"
        }
    }

    /// The number of the control it is about.
    public var control: Int? {
        switch self {
        case .press(let control, _), .type(let control, _), .scroll(let control, _, _): control
        case .hover(let control), .select(let control, _), .read(let control), .point(let control, _): control
        default: nil
        }
    }

    /// Whether it only says something to the user.
    public var isSpoken: Bool {
        switch self {
        case .say, .ask, .done: true
        default: false
        }
    }

    /// Whether it names a place in a screenshot.
    public var isByPosition: Bool {
        switch self {
        case .click, .drag, .circle, .arrow: true
        default: false
        }
    }

    /// What the user reads while it happens: "Pressing Search".
    public func doing(on screen: Snapshot?) -> String {
        func name(_ control: Int?) -> String {
            let label = control.flatMap { number in screen?.controls.first { $0.number == number } }.map { $0.label.isEmpty ? "a \($0.role)" : $0.label }
            return label.map { $0.count > 40 ? $0.prefix(39) + "…" : $0 } ?? "a control"
        }
        return switch self {
        case .press(let control, _): "Pressing \(name(control))"
        case .click: "Clicking"
        case .type(let control?, _): "Typing in \(name(control))"
        case .type: "Typing"
        case .key(let combo): "Pressing \(combo.text)"
        case .scroll: "Scrolling"
        case .drag: "Dragging"
        case .hover(let control): "Pointing at \(name(control))"
        case .select(_, let option): "Choosing \(option)"
        case .read: "Reading"
        case .look: "Looking"
        case .copy: "Copying"
        case .paste: "Pasting"
        case .open(let name): "Opening \(name)"
        case .menu(let path): "Choosing \(path.last ?? "")"
        case .window(let app, _): "Arranging \(app)"
        case .wait: "Waiting a moment"
        case .write(let app, _, _): "Writing in \(app)"
        case .run: "Running a command"
        case .say, .ask, .done, .point, .circle, .arrow, .clear: "Working on it"
        }
    }
}

extension KeyCombo {
    /// As `KeyCombo` reads it: `cmd+shift+t`.
    public var text: String { (Modifier.allCases.filter(modifiers.contains).map(\.rawValue) + [key]).joined(separator: "+") }
}
