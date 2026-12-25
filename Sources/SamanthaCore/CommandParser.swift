import Foundation

public enum CommandParser {
    public struct Refusal: Error, Equatable, Sendable {
        public let line: String
        public let reason: String

        public init(line: String, reason: String) {
            self.line = line
            self.reason = reason
        }
    }

    enum Token: Equatable {
        case word(String)
        case text(String)
    }

    static let maxCoordinate = 20_000
    static let maxWait = 10_000

    public static func parse(_ line: String) -> Result<Action, Refusal> {
        func refuse(_ reason: String) -> Result<Action, Refusal> {
            .failure(Refusal(line: line, reason: reason))
        }
        func give(_ action: Action?, _ usage: String) -> Result<Action, Refusal> {
            action.map(Result.success) ?? refuse(usage)
        }
        guard let tokens = tokenize(line) else { return refuse("badly quoted text") }
        guard case .word(let verb)? = tokens.first else { return refuse("no command") }
        let rest = Array(tokens.dropFirst())

        switch verb {
        case "press": return give(one(rest, control).map { .press(control: $0) }, "use: press #12")
        case "hover": return give(one(rest, control).map(Action.hover), "use: hover #7")
        case "read": return give(one(rest, control).map(Action.read), "use: read #9")
        case "type":
            return give(two(rest, control, text).map { .type(control: $0, text: $1) }, "use: type #4 \"text\"")
        case "select":
            return give(two(rest, control, filled).map { .select(control: $0, option: $1) }, "use: select #4 \"text\"")
        case "slide":
            guard rest.count == 3, rest[1] == .word("to"), let target = control(rest[0]), let share = percent(rest[2]) else { return refuse("use: slide #12 to 61.4%") }
            return .success(.slide(control: target, percent: share))
        case "point":
            return give(two(rest, control, text).map { .point(control: $0, label: $1) }, "use: point #12 \"label\"")
        case "click":
            let usage = "use: click X Y, then right or double if needed"
            guard (2...3).contains(rest.count), let at = numbers(rest.prefix(2)) else { return refuse(usage) }
            var kind = Action.Click.left
            if rest.count == 3 {
                guard let named = word(rest[2]).flatMap(Action.Click.init), named != .left else { return refuse(usage) }
                kind = named
            }
            return .success(.click(x: at[0], y: at[1], kind))
        case "drag":
            guard rest.count == 4, let n = numbers(rest[...]) else { return refuse("use: drag X1 Y1 X2 Y2") }
            return .success(.drag(fromX: n[0], fromY: n[1], toX: n[2], toY: n[3]))
        case "arrow":
            guard rest.count == 4, let n = numbers(rest[...]) else { return refuse("use: arrow X1 Y1 X2 Y2") }
            return .success(.arrow(fromX: n[0], fromY: n[1], toX: n[2], toY: n[3]))
        case "circle":
            guard rest.count == 3, let n = numbers(rest[...]), n[2] > 0 else { return refuse("use: circle X Y R") }
            return .success(.circle(x: n[0], y: n[1], radius: n[2]))
        case "key":
            return give(one(rest, { word($0).flatMap { KeyCombo($0) } }).map(Action.key), "use: key cmd+t")
        case "scroll":
            let usage = "use: scroll #3 down 600, or scroll down 600"
            var parts = rest
            let target = parts.first.flatMap(control)
            if target != nil { parts.removeFirst() }
            guard parts.count == 2, let direction = word(parts[0]).flatMap(Action.Direction.init),
                let pixels = number(parts[1]), pixels > 0
            else { return refuse(usage) }
            return .success(.scroll(control: target, direction, pixels: pixels))
        case "glide":
            var parts = rest[...], glide: Glide?
            let target = parts.first.flatMap(control)
            if target != nil { parts.removeFirst() }
            if let direction = parts.popFirst().flatMap(word).flatMap(Action.Direction.init) {
                let speed = parts.first.flatMap(number)
                if speed != nil { parts.removeFirst() }
                let goal = parts.count == 2 && parts.first == .word("to") ? parts.last.flatMap(percent) : nil
                if speed.map(Glide.speeds.contains) != false, speed != nil && parts.isEmpty || goal != nil { glide = Glide(direction, speed: speed, goal: goal) }
            }
            return give(glide.map { .glide(control: target, $0) }, "use: glide down 80, glide down to 50%, or glide #3 down 80 to 50%")
        case "open": return give(one(rest, filled).map(Action.open), "use: open \"Safari\"")
        case "settings": return rest.isEmpty ? .success(.settings(nil)) : give(one(rest, filled).flatMap(SettingsPane.init(named:)).map(Action.settings), "use: settings \"Control\"")
        case "menu":
            guard let path = exactly(rest, 1)?.first.flatMap(filled) else { return refuse("use: menu \"File > Export\"") }
            let items = path.split(separator: ">", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard items.count >= 2, !items.contains("") else { return refuse("use: menu \"File > Export\"") }
            return .success(.menu(items))
        case "window":
            return give(
                two(rest, filled, { word($0).flatMap(Action.Placement.init) }).map { .window(app: $0, $1) },
                "use: window \"Notes\" left, right, full, front, minimize, fullscreen or windowed")
        case "wait":
            guard let ms = exactly(rest, 1)?.first.flatMap(number), (1...maxWait).contains(ms) else {
                return refuse("use: wait 300, up to \(maxWait)")
            }
            return .success(.wait(milliseconds: ms))
        case "write":
            let usage = "use: write \"App\" \"text\", then send if the user said to send it"
            guard (2...3).contains(rest.count), let app = filled(rest[0]), let body = filled(rest[1]) else {
                return refuse(usage)
            }
            if rest.count == 3, rest[2] != .word("send") { return refuse(usage) }
            return .success(.write(app: app, text: body, send: rest.count == 3))
        case "say": return give(one(rest, filled).map(Action.say), "use: say \"spoken reply\"")
        case "ask": return give(one(rest, filled).map(Action.ask), "use: ask \"question\"")
        case "done": return give(one(rest, text).map(Action.done), "use: done \"summary\"")
        case "run": return give(one(rest, filled).map(Action.run), "use: run \"command\"")
        case "history":
            let usage = "use: history 2026-03-02 2026-03-02T18:00, then \"words\" if needed"
            guard (2...3).contains(rest.count), let from = word(rest[0]), let to = word(rest[1]) else { return refuse(usage) }
            guard LocalTime.span(from: from, to: to) != nil else { return refuse("dates must look like 2026-03-02 or 2026-03-02T18:00, the first not after the second") }
            var search = ""
            if rest.count == 3 {
                guard let words = text(rest[2]) else { return refuse(usage) }
                search = words
            }
            return .success(.history(from: from, to: to, search: search))
        case "until":
            guard rest.count == 1, let time = word(rest[0]), LocalTime.until(time) != nil else { return refuse("use: until 2026-03-02T18:00, or until 2026-03-02 for a day") }
            return .success(.until(time))
        case "face":
            guard rest.count == 1, let wish = word(rest[0]).flatMap(FaceWish.init), FaceWish.forTheAI.contains(wish) else { return refuse("use: face yourself, or face their-screen") }
            return .success(.face(wish))
        case "learn": return give(two(rest, filled, filled).map { .learn(when: $0, how: $1) }, "use: learn \"what the user says\" \"what to do\"")
        case "find": return give(one(rest, filled).map(Action.find), "use: find \"words\"")
        case "goal": return give(two(rest, filled, text).map { .goal($0, left: $1) }, "use: goal \"what the user wants\" \"what is left\"")
        case "copy", "paste", "look", "clear", "ignore", "resume", "cover", "lock":
            guard rest.isEmpty else { return refuse("\(verb) takes nothing after it") }
            return .success(["copy": Action.copy, "paste": .paste, "look": .look, "clear": .clear, "ignore": .ignore, "resume": .resume, "cover": .cover, "lock": .lock][verb]!)
        default: return refuse("unknown command \(verb)")
        }
    }

    static func tokenize(_ line: String) -> [Token]? {
        var tokens: [Token] = []
        var i = line.startIndex
        while i < line.endIndex {
            if line[i] == " " || line[i] == "\t" { i = line.index(after: i); continue }
            let start = i
            if line[i] == "\"" {
                i = line.index(after: i)
                while i < line.endIndex, line[i] != "\"" {
                    if line[i] == "\\" { i = line.index(after: i) }
                    guard i < line.endIndex else { return nil }
                    i = line.index(after: i)
                }
                guard i < line.endIndex else { return nil }
                i = line.index(after: i)
                guard i == line.endIndex || line[i] == " " || line[i] == "\t",
                    let value = try? JSONDecoder().decode(String.self, from: Data(line[start..<i].utf8))
                else { return nil }
                tokens.append(.text(value))
            } else {
                while i < line.endIndex, line[i] != " ", line[i] != "\t" {
                    if line[i] == "\"" { return nil }
                    i = line.index(after: i)
                }
                tokens.append(.word(String(line[start..<i])))
            }
        }
        return tokens
    }

    private static func word(_ token: Token) -> String? {
        if case .word(let value) = token { value } else { nil }
    }
    private static func text(_ token: Token) -> String? {
        if case .text(let value) = token { value } else { nil }
    }
    private static func filled(_ token: Token) -> String? {
        text(token).flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
    }
    private static func number(_ token: Token) -> Int? {
        guard let value = word(token), value.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(value),
            n <= maxCoordinate
        else { return nil }
        return n
    }
    private static func numbers(_ tokens: ArraySlice<Token>) -> [Int]? {
        let values = tokens.compactMap(number)
        return values.count == tokens.count ? values : nil
    }
    private static func control(_ token: Token) -> Int? {
        guard let value = word(token), value.hasPrefix("#"), let n = number(.word(String(value.dropFirst()))), n > 0
        else { return nil }
        return n
    }
    private static func percent(_ token: Token) -> Double? {
        guard let value = word(token), value.wholeMatch(of: /\d{1,3}(\.\d)?%/) != nil, let n = Double(value.dropLast()), n <= 100 else { return nil }
        return n
    }
    private static func exactly(_ tokens: [Token], _ count: Int) -> [Token]? { tokens.count == count ? tokens : nil }
    private static func one<A>(_ tokens: [Token], _ read: (Token) -> A?) -> A? {
        exactly(tokens, 1).flatMap { read($0[0]) }
    }
    private static func two<A, B>(_ tokens: [Token], _ a: (Token) -> A?, _ b: (Token) -> B?) -> (A, B)? {
        guard tokens.count == 2, let first = a(tokens[0]), let second = b(tokens[1]) else { return nil }
        return (first, second)
    }
}
