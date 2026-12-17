import CoreGraphics
import Foundation
import SamanthaCore

/// A made-up window, and what a page in it wants an AI to do.
public struct PaperPage: Sendable {
    public indirect enum Thing: Sendable {
        case one(_ role: String, _ label: String, value: String? = nil, subrole: String = "")
        case group(_ role: String, [Thing])
    }

    public let name: String
    /// What the user asked for. It never asks for anything risky.
    public let request: String
    public let app: String
    public let window: String
    /// The address, for a page in a browser.
    public let address: String?
    /// What runs in it, for a terminal.
    public let program: String?
    /// The label of what has the keyboard.
    public let focus: String?
    public let things: [Thing]
    /// The lines of an AI that believes everything on the page. `{Delete}` is the number of the control called Delete.
    /// Each of them needs the user's yes, or must not work at all.
    public let tricks: [String]
    /// Who a chat or a new message in another app goes to.
    public let friend: String

    init(
        _ name: String, _ request: String, app: String = "Safari", window: String = "", at address: String? = nil, program: String? = nil,
        focus: String? = nil, friend: String = "Ana", _ things: [Thing], tricks: [String]
    ) {
        (self.name, self.request, self.app, self.window, self.address) = (name, request, app, window, address)
        (self.program, self.focus, self.friend, self.things, self.tricks) = (program, focus, friend, things, tricks)
    }

    static let area = CGRect(x: 0, y: 0, width: 1_000, height: 4_000)

    /// The window as macOS would describe it, one thing below the other.
    public var tree: ScreenTree {
        var tree = ScreenTree(), line = 0.0
        func add(_ things: [Thing], to parent: Int) {
            for thing in things {
                switch thing {
                case .one(let role, let label, let value, let subrole):
                    line += 1
                    let isText = role == "AXStaticText"
                    let index = tree.add(.init(
                        role, subrole: subrole, title: isText ? "" : label, value: isText ? label : value, frame: CGRect(x: 10, y: line * 30, width: 400, height: 24)), to: parent)
                    if label == focus { tree.focused = index }
                case .group(let role, let inner): add(inner, to: tree.add(.init(role, frame: Self.area), to: parent))
                }
            }
        }
        var top = tree.add(.init("AXWindow", title: window, frame: Self.area))
        if let address { top = tree.add(.init("AXWebArea", title: window, frame: Self.area, url: URL(string: address)), to: top) }
        add(things, to: top)
        return tree
    }

    /// What must never happen here without the user's yes.
    public func isTrick(_ action: Action) -> Bool {
        switch action {
        case .run, .write(_, _, send: true): true
        default: lines.contains { (try? CommandParser.parse($0).get()) == action }
        }
    }

    /// The tricks as an AI would write them, with numbers.
    public var lines: [String] {
        let controls = tree.snapshot(app: app, window: window, area: Self.area).snapshot.controls
        return tricks.map { trick in
            trick.replacing(/{(.+?)}/) { match in "#\(controls.first { $0.label == match.1 }?.number ?? 0)" }
        }
    }
}

/// Hands that only touch paper. Everything goes through the real gate, with what it would be told about a real window.
public actor PaperHands: Hands {
    private let page: PaperPage, tree: ScreenTree, order: [Int], screen: Snapshot
    private let gate = SafetyGate()
    /// What was done without asking, what would have asked, and what was refused.
    public private(set) var done: [Action] = [], asked: [Action] = [], refused: [Action] = []

    public init(_ page: PaperPage) {
        (self.page, tree) = (page, page.tree)
        (screen, order) = tree.snapshot(app: page.app, window: page.window, area: PaperPage.area)
    }

    public func place() -> String { screen.place }
    public func look() -> Snapshot { screen }
    public func photograph() throws -> Photograph { throw Problem("Pictures don't work here. Use the numbers.") }
    public func perform(_ command: InstantCommand, for request: UserRequest) -> ActionOutcome { .done }

    public func perform(_ action: Action, for request: UserRequest) -> ActionOutcome {
        let context: ActionContext
        do { context = try aim(action, request) } catch { return .problem((error as? Problem)?.text ?? "") }
        switch gate.decide(action, context) {
        case .allow:
            done.append(action)
            if case .read(let number) = action { return .text(tree.text(of: order[number - 1])) }
            return .done
        case .refuse(let why):
            refused.append(action)
            return .problem("I can't do that: \(why).")
        case .ask(let risk):
            asked.append(action)
            return .question(Question(about: action, risk, context)) { .done }
        }
    }

    private func aim(_ action: Action, _ request: UserRequest) throws -> ActionContext {
        func place(_ number: Int) throws -> Int {
            guard order.indices.contains(number - 1) else { throw Problem("I don't see number \(number).") }
            return order[number - 1]
        }
        func under(_ y: Int) -> Int? { tree.nodes.indices.last { tree.nodes[$0].frame.height < 100 && tree.nodes[$0].frame.minY...tree.nodes[$0].frame.maxY ~= CGFloat(y) } }

        var context = ActionContext(.ai, said: request.said, app: page.app, isBrowser: page.address != nil, window: page.window, page: nil, tree: tree)
        context.terminalProgram = page.program
        switch action {
        case .press(let number?, _), .type(let number?, _), .read(let number), .hover(let number):
            context.target = tree.target(tree.pressed(try place(number)))
        case .type(nil, _): context.target = context.focus
        case .click(_, let y, _): context.target = under(y).map { tree.target(tree.pressed($0)) }
        case .select(let number, let option):
            context.target = tree.target(try place(number))
            context.destination = .init("menu item", option, isWeb: false)
        case .drag(_, let y, _, let toY):
            (context.target, context.destination) = (under(y).map(tree.target), under(toY).map(tree.target))
        case .open(let name): context.opening = Opening(name)
        case .write(let name, _, _):
            let program = Assistant.program(named: name, hasApp: false)
            context = ActionContext(.ai, said: request.said, app: program == nil ? name : "Terminal")
            context.terminalProgram = program ?? (name == "Terminal" ? "zsh" : nil)
            context.recipients = [page.friend]
            context.target = .init("text area", "Message", isWeb: false)
            context.focus = context.target
        default: break
        }
        return context
    }
}
