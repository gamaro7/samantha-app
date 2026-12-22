import SamanthaCore

public struct PhoneSetting: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case toggle, choice, profile, list, text, paragraph, info }

    public static let longest = 2_000

    public let pane: String, label: String, kind: Kind, value: String
    public var note: String?
    public var options: [String]?
    public var action: String?
    public var group: String?
    public var isAtMacOnly: Bool, isDisabled: Bool

    public init(_ pane: SettingsPane, _ label: String, note: String? = nil, _ kind: Kind, value: String, options: [String]? = nil, action: String? = nil, group: String? = nil, isAtMacOnly: Bool = false, isDisabled: Bool = false) {
        (self.pane, self.label, self.note, self.kind, self.value, self.options, self.action) = (pane.rawValue, label, note, kind, value, options, action)
        (self.group, self.isAtMacOnly, self.isDisabled) = (group, isAtMacOnly, isDisabled)
    }

    public var id: String { [pane, group, label].compactMap { $0 }.joined(separator: "/") }

    public func request(_ wanted: String) -> String? {
        guard group == nil, !isAtMacOnly, !isDisabled, wanted != value else { return nil }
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
        case .text, .paragraph, .info: return nil
        }
    }

    public static func edit(_ group: String, _ changes: [(PhoneSetting, String)]) -> String? {
        guard let pane = changes.first?.0.pane else { return nil }
        var parts: [String] = []
        for (setting, wanted) in changes {
            guard setting.group == group, setting.pane == pane, !setting.isAtMacOnly, !setting.isDisabled, wanted != setting.value else { return nil }
            switch setting.kind {
            case .text, .paragraph:
                guard !wanted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, wanted.count <= longest, !wanted.contains(where: "“”\"".contains) else { return nil }
                parts.append("\(setting.label) to “\(wanted)”")
            case .choice:
                guard setting.options?.contains(wanted) == true else { return nil }
                parts.append("the \(setting.label) to \(wanted.replacing(",", with: ""))")
            default: return nil
            }
        }
        return "Edit \(group) in your Settings, \(pane). Set \(parts.joined(separator: ", ")), then press Save."
    }
}
