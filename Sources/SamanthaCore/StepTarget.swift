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

    func isNamedWhole(in text: String) -> Bool {
        let said = Words.normalized(text), done = zip(said, said.dropFirst()).filter { ["it", "that", "this", "them"].contains($1) }.map(\.0)
        let verbs = labels.compactMap { Words.normalized($0).first }.filter(done.contains)
        return isAll(Self.words(text).intersection(Self.words((people + labels + group).joined(separator: " "))).subtracting(Self.words(verbs.joined(separator: " "))))
    }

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
