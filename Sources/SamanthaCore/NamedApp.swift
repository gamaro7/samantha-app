/// Finds the app someone means among those that are there.
public enum NamedApp {
    private static let nicknames = [
        "vs code": "visual studio code", "code": "visual studio code", "vscode": "visual studio code", "iterm": "iterm2", "settings": "system settings",
        "system preferences": "system settings", "preferences": "system settings", "quicktime": "quicktime player", "claude code": "claude",
    ]
    /// Makers and endings that people leave out: "Chrome", "Word", "Zoom".
    private static let optional: Set<String> = ["google", "microsoft", "adobe", "apple", "app", "us", "desktop"]

    /// Nil when none fits, or when several fit equally well.
    public static func match(_ spoken: String, in names: [String]) -> String? {
        var wanted = Words.normalized(spoken)
        if let full = nicknames[wanted.joined(separator: " ")], !names.contains(where: { Words.normalized($0) == wanted }) { wanted = Words.normalized(full) }
        guard !wanted.isEmpty else { return nil }
        let apps = names.map { (name: $0, words: Words.normalized($0)) }
        func only(_ fits: ([String]) -> Bool) -> String? {
            let found = Set(apps.filter { fits($0.words) }.map(\.name))
            return found.count == 1 ? found.first : nil
        }
        // "Face time" and "FaceTime" sound the same.
        return apps.first { $0.words == wanted }?.name ?? only { $0.joined() == wanted.joined() }
            ?? only { words in words.filter { !optional.contains($0) }.joined() == wanted.filter { !optional.contains($0) }.joined() && !words.allSatisfy(optional.contains) }
            ?? (wanted.joined().count >= 4 && !wanted.allSatisfy(optional.contains) ? only { $0.starts(with: wanted) } : nil)
    }
}
