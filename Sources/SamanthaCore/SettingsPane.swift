public enum SettingsPane: String, CaseIterable, Sendable {
    case general = "General", profiles = "Characters", voice = "Voice", ai = "AI", control = "Control", remote = "Remote", learned = "Learned", permissions = "Permissions", privacy = "Privacy", help = "Help"

    public init?(named name: String) {
        guard let pane = Self.allCases.first(where: { Words.normalized($0.rawValue) == Words.normalized(name) }) else { return nil }
        self = pane
    }
}

public enum SoundUse: String, CaseIterable, Sendable { case microphone = "Microphone", speaker = "Speaker" }

public struct OwnSetting: Equatable, Sendable {
    public let pane: SettingsPane, label: String, value: String, note: String, until: String?

    public init(_ pane: SettingsPane, _ label: String, _ value: String, note: String = "", until: String? = nil) {
        (self.pane, self.label, self.value, self.note, self.until) = (pane, label, value, note, until)
    }

    public static func list(_ settings: [OwnSetting]) -> String {
        SettingsPane.allCases.compactMap { pane in
            let lines = settings.filter { $0.pane == pane }.map(\.line)
            return lines.isEmpty ? nil : ([pane.rawValue] + lines).joined(separator: "\n")
        }.joined(separator: "\n")
    }

    private var line: String {
        let now = [value, until.map { "can't be changed until \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return "- " + [now.isEmpty ? label : "\(label): \(now)", note].filter { !$0.isEmpty }.joined(separator: ". ").replacing(/\s+/, with: " ")
    }
}
