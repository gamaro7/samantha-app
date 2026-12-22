import SamanthaCore

public struct PhoneSetting: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case toggle, choice, profile, list, info }

    public let pane: String, label: String, kind: Kind, value: String
    public var note: String?
    public var options: [String]?
    public var action: String?
    public var isAtMacOnly: Bool, isDisabled: Bool

    public init(_ pane: SettingsPane, _ label: String, note: String? = nil, _ kind: Kind, value: String, options: [String]? = nil, action: String? = nil, isAtMacOnly: Bool = false, isDisabled: Bool = false) {
        (self.pane, self.label, self.note, self.kind, self.value, self.options, self.action) = (pane.rawValue, label, note, kind, value, options, action)
        (self.isAtMacOnly, self.isDisabled) = (isAtMacOnly, isDisabled)
    }

    public var id: String { "\(pane)/\(label)" }

    public func request(_ wanted: String) -> String? {
        guard !isAtMacOnly, !isDisabled, wanted != value else { return nil }
        switch kind {
        case .toggle:
            guard ["On", "Off"].contains(wanted) else { return nil }
            return "Turn \(label) \(wanted.lowercased()) in your Settings, \(pane)."
        case .choice:
            guard options?.contains(wanted) == true else { return nil }
            return "Set \(label) to \(wanted) in your Settings, \(pane)."
        case .profile:
            guard options?.contains(wanted) == true else { return nil }
            return "Switch to \(wanted)."
        case .list:
            guard let action, options?.contains(wanted) == true else { return nil }
            return "\(action) “\(wanted)” under \(label) in your Settings, \(pane)."
        case .info: return nil
        }
    }
}
