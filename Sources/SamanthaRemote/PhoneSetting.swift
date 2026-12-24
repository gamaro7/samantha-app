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
    public var until: String?

    public init(_ pane: SettingsPane, _ label: String, note: String? = nil, _ kind: Kind, value: String, options: [String]? = nil, action: String? = nil, group: String? = nil, isAtMacOnly: Bool = false, until: String? = nil) {
        (self.pane, self.label, self.note, self.kind, self.value, self.options, self.action) = (pane.rawValue, label, note, kind, value, options, action)
        (self.group, self.isAtMacOnly, self.isDisabled, self.until) = (group, isAtMacOnly, until != nil, until)
    }

    public var id: String { [pane, group, label].compactMap { $0 }.joined(separator: "/") }

    public func takes(_ wanted: String) -> Bool {
        guard !isAtMacOnly, !isDisabled, wanted != value else { return false }
        return switch kind {
        case .toggle: ["On", "Off"].contains(wanted)
        case .choice, .profile, .list: options?.contains(wanted) == true
        case .text, .paragraph: wanted.count <= Self.longest
        case .info: false
        }
    }
}
