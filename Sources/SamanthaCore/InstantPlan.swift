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
        case .more(let amount): if let glide = last?.scrolled, last?.glide == nil || amount != .normal { .scroll(glide.direction, amount) } else { amount == .normal ? last : nil }
        case .scroll(let direction, .normal): last?.glide.flatMap { Steering(way: .to(direction)).glide(after: $0) }.map(InstantCommand.glide) ?? self
        case .steer(let steering):
            steering.glide(after: last?.scrolled).flatMap { glide in
                guard steering.isOnlyAWay, steering.isFollowUp, last?.glide == nil else { return .glide(glide) }
                return if case .end = steering.way { nil } else { .scroll(glide.direction, .normal) }
            }
        default: self
        }
    }

    private var scrolled: Glide? { if case .scroll(let direction, _) = self { Glide(direction) } else { glide } }

    public func repeatable(after last: InstantCommand?) -> InstantCommand? {
        switch self {
        case .showNumbers, .hideNumbers, .cover, .lock, .leaving: last
        case .glide(let glide): .glide(Glide(glide.direction, speed: glide.speed))
        default: isByNumber ? nil : self
        }
    }

    public func plan(on screen: Snapshot) -> InstantPlan {
        switch self {
        case .scroll(let direction, let amount): return .act([.scroll(control: nil, direction, pixels: amount.pixels)])
        case .glide(let glide): return .act([.glide(control: nil, glide)])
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
        case .find(let text): return .act([.key(KeyCombo([.cmd], "f")), .type(control: nil, text: text)])
        case .open(let name): return .act([.open(name)])
        case .settings(let pane): return .act([.settings(pane)])
        case .switchTo(let app): return .act([.window(app: app, .front)])
        case .arrange(let app, let place): return .act([.window(app: app ?? screen.app, place)])
        case .fullScreen(let isFilm): return .act([.window(app: screen.app, isFilm ? .fullScreen : .full)])
        case .showNumbers: return .numbers(shown: true)
        case .hideNumbers: return .numbers(shown: false)
        case .cover, .leaving: return .act([.cover])
        case .lock: return .act([.lock])
        case .again, .more, .steer: return .problem("There is nothing to repeat yet.")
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
