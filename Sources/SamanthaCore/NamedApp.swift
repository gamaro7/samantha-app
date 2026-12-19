public enum NamedApp {
    private static let nicknames = [
        "vs code": "visual studio code", "code": "visual studio code", "vscode": "visual studio code", "iterm": "iterm2", "settings": "system settings",
        "system preferences": "system settings", "preferences": "system settings", "quicktime": "quicktime player", "claude code": "claude",
    ]
    private static let optional: Set<String> = ["google", "microsoft", "adobe", "apple", "app", "us", "desktop"]

    public static func match(_ spoken: String, in names: [String]) -> String? {
        var wanted = Words.normalized(spoken)
        if let full = nicknames[wanted.joined(separator: " ")], !names.contains(where: { Words.normalized($0) == wanted }) { wanted = Words.normalized(full) }
        guard !wanted.isEmpty else { return nil }
        let apps = names.map { (name: $0, words: Words.normalized($0)) }
        func only(_ fits: ([String]) -> Bool) -> String? {
            let found = Set(apps.filter { fits($0.words) }.map(\.name))
            return found.count == 1 ? found.first : nil
        }
        return apps.first { $0.words == wanted }?.name ?? only { $0.joined() == wanted.joined() }
            ?? only { words in words.filter { !optional.contains($0) }.joined() == wanted.filter { !optional.contains($0) }.joined() && !words.allSatisfy(optional.contains) }
            ?? (wanted.joined().count >= 4 && !wanted.allSatisfy(optional.contains) ? only { $0.starts(with: wanted) } : nil)
    }

    public static func mentioned(in said: String, among names: [String]) -> String? {
        let words = Words.normalized(said)
        let found = Set(names).compactMap { name -> (name: String, words: [String])? in
            let own = Words.normalized(name).filter { !optional.contains($0) && $0 != "browser" }
            return !own.isEmpty && Words.appears(own, in: words) ? (name, own) : nil
        }
        let widest = found.filter { one in !found.contains { $0.words.count > one.words.count && Words.appears(one.words, in: $0.words) } }
        return widest.count == 1 ? widest[0].name : nil
    }
}
