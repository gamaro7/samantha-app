import Foundation

/// What an instant command does on the screen in front.
public enum InstantPlan: Equatable, Sendable {
    case act([Action])
    case numbers(shown: Bool)
    case problem(String)
}

extension InstantCommand {
    /// "Again" and "a bit more" as the command they repeat. Nil when there is nothing to repeat.
    public func resolved(after last: InstantCommand?) -> InstantCommand? {
        switch self {
        case .again: last
        case .more(let amount): if case .scroll(let direction, _)? = last { .scroll(direction, amount) } else { amount == .normal ? last : nil }
        default: self
        }
    }

    public func plan(on screen: Snapshot) -> InstantPlan {
        switch self {
        case .scroll(let direction, let amount): return .act([.scroll(control: nil, direction, pixels: amount.pixels)])
        case .click(.pointer, let kind): return .act([.press(control: nil, kind)])
        case .click(.number(let number), let kind):
            guard screen.controls.contains(where: { $0.number == number }) else { return .problem("I don't see number \(number).") }
            return .act([.press(control: number, kind)])
        case .click(.label(let label), let kind):
            let found = screen.controls(named: label)
            switch found.count {
            case 0: return .problem("I don't see “\(label)”.")
            case 1: return .act([.press(control: found[0].number, kind)])
            default: return .problem("There are \(found.count) of those. Say “show numbers”, then a number.")
            }
        case .type(let text): return .act([.type(control: nil, text: text)])
        case .key(let combo, let times): return .act(Array(repeating: .key(combo), count: times))
        case .find(let text): return .act([.key(KeyCombo([.cmd], "f")), .wait(milliseconds: 250), .type(control: nil, text: text)])
        case .open(let name): return .act([.open(name)])
        case .switchTo(let app): return .act([.window(app: app, .front)])
        case .arrange(let app, let place): return .act([.window(app: app ?? screen.app, place)])
        case .showNumbers: return .numbers(shown: true)
        case .hideNumbers: return .numbers(shown: false)
        case .again, .more: return .problem("There is nothing to repeat yet.")
        }
    }
}

extension InstantCommand.Amount {
    var pixels: Int {
        switch self {
        case .little: 150
        case .normal: 500
        case .lot: 1_500
        // Further than any page is long in one go. Scrolling past the end does nothing.
        case .end: 100_000
        }
    }
}

extension Snapshot {
    /// The controls someone means by a spoken name: those called exactly that, or else those that begin with it, or
    /// else those that have it somewhere.
    public func controls(named name: String) -> [Control] {
        let wanted = Words.normalized(name)
        guard !wanted.isEmpty else { return [] }
        let named = controls.filter { $0.isEnabled && $0.role != Self.page }.map { (control: $0, words: Words.normalized($0.label)) }
        // "Log in" and "Login" sound the same.
        let exact = named.filter { $0.words.joined() == wanted.joined() }
        let starting = exact.isEmpty ? named.filter { $0.words.starts(with: wanted) } : exact
        let found = starting.isEmpty ? named.filter { words in words.words.indices.contains { words.words[$0...].starts(with: wanted) } } : starting
        return found.map(\.control)
    }
}
