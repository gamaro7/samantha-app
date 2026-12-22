public enum SettingsPane: String, CaseIterable, Sendable {
    case general = "General", profiles = "Profiles", voice = "Voice", ai = "AI", control = "Control", remote = "Remote", learned = "Learned", permissions = "Permissions", privacy = "Privacy", help = "Help"

    public init?(named name: String) {
        guard let pane = Self.allCases.first(where: { Words.normalized($0.rawValue) == Words.normalized(name) }) else { return nil }
        self = pane
    }
}
