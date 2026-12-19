import Foundation

public enum InstantPlan: Equatable, Sendable {
    case act([Action])
    case numbers(shown: Bool)
    case problem(String)
}

extension InstantCommand {
    public func resolved(after last: InstantCommand?) -> InstantCommand? {
        switch self {
        case .again: last
        case .more(let amount): if case .scroll(let direction, _)? = last { .scroll(direction, amount) } else { amount == .normal ? last : nil }
        default: self
        }
    }

    public func repeatable(after last: InstantCommand?) -> InstantCommand? {
        switch self {
        case .showNumbers, .hideNumbers: last
        default: isByNumber ? nil : self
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
        case .end: 100_000
        }
    }
}

extension Snapshot {
    public func controls(named name: String) -> [Control] {
        let wanted = Words.normalized(name)
        guard !wanted.isEmpty else { return [] }
        let named = controls.filter { $0.isEnabled && $0.role != Self.page }.map { (control: $0, words: Words.normalized($0.label)) }
        let exact = named.filter { $0.words.joined() == wanted.joined() }
        if wanted.count == 1, Int(wanted[0]) != nil { return exact.map(\.control) }
        let starting = exact.isEmpty ? named.filter { $0.words.starts(with: wanted) } : exact
        let found = starting.isEmpty ? named.filter { Words.appears(wanted, in: $0.words) } : starting
        return found.map(\.control)
    }
}
