import Foundation

struct StepTarget: Hashable, Sendable {
    var people: [String] = [], items: [String] = [], labels: [String] = [], group: [String] = [], places: [String] = [], number = ""

    init() {}

    init(of action: Action, _ risk: Risk, _ c: ActionContext) {
        places = [c.app, c.site ?? ""]
        if risk == .send { people = c.recipients }
        switch action {
        case .open(let name):
            items = [name]
            if case .website(let url)? = c.opening { items.append(url.host() ?? "") }
        case .select(_, let option): labels = [option]
        case .menu(let path): labels = path.suffix(1)
        case .key:
            if case .item(let path) = c.keyMenu { labels = path.suffix(1) }
            if risk == .erase, c.selection == nil { items = [c.named(by: action)?.label ?? ""] }
        case .slide(_, let percent): (labels, number) = ([c.target?.label ?? ""], Action.percent(percent))
        case .press, .click, .drag: if risk != .send { labels = [c.named(by: action)?.label ?? ""] }
        default: break
        }
        if risk == .erase, let selection = c.selection { selection.count == 1 ? items.append(selection.name) : group.append(selection.name) }
    }

    func isAll(_ named: Set<String>) -> Bool { named.isSubset(of: own(in: named)) }

    enum Naming { case whole, begun, part }

    func naming(in text: String) -> Naming {
        let label = (labels.first.map(Words.normalized) ?? []).filter(Self.isTelling), own = Self.words(labels.joined(separator: " "))
        let named = Self.words(text).intersection(own.union(Self.words((people + group).joined(separator: " "))))
        if isAll(named) { return named.isDisjoint(with: own) || RequestKind.stems(label).isSubset(of: RequestKind.stems(Words.normalized(text))) ? .whole : .begun }
        guard isAll(named.subtracting(own)), let verb = label.first, let said = Question.clauses(of: text).first(where: { $0.contains(verb) }) else { return .part }
        let after = said.drop { $0 != verb }.dropFirst(), hasPronoun = after.first.map { ["it", "that", "this", "them"].contains($0) } ?? false
        let isStart = label.dropFirst().starts(with: after.filter(Self.isTelling))
        return hasPronoun && isStart ? .whole : hasPronoun || isStart ? .begun : .part
    }

    private static func isTelling(_ word: String) -> Bool { word != "them" && !Question.agreeing.contains(word) }

    func spoken(in text: String) -> String? {
        let own = own(in: Self.words(text)), said = Words.normalized(text).filter { !Self.words($0).isDisjoint(with: own) }
        return said.isEmpty || said.contains(where: Question.turns) ? nil : said.joined(separator: " ")
    }

    private func own(in named: Set<String>) -> Set<String> {
        let numbers = named.filter { $0.allSatisfy(\.isNumber) }, all = (items + labels + [number]).joined(separator: " ")
        let isTheNumber = all.matches(of: /\d[\d.,:]*/).count == 1 && numbers == Self.words(all).filter { $0.allSatisfy(\.isNumber) }
        guard numbers.isEmpty || isTheNumber else { return [] }
        let inPart = Self.words((items + places + (isTheNumber ? [number] : [])).joined(separator: " "))
        return inPart.union(labels.map(Self.words).filter { $0.isSubset(of: named) }.joined()).union(person(in: named)).intersection(named)
    }

    private func person(in named: Set<String>) -> Set<String> {
        guard people.count == 1, let name = people.first else { return [] }
        let isOneName = name.split(separator: " ").allSatisfy { $0.first?.isUppercase == true && $0.allSatisfy { $0.isLetter || "'’-".contains($0) } }
        return isOneName || Self.words(name).isSubset(of: named) ? Self.words(name) : []
    }

    private static let empty = Question.agreeing.union(["none", "nothing", "them", "these", "those", "me", "my", "him", "her", "your", "the", "a", "an", "to", "on", "in", "at", "for", "of", "dot"])

    static func words(_ text: String) -> Set<String> {
        let all = Words.normalized(text.replacing("%", with: " percent")).map { $0.hasSuffix("'s") ? String($0.dropLast(2)) : $0 }
        return RequestKind.stems(all.filter { !empty.contains($0) })
    }
}
