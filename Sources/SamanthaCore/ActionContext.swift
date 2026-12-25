import Foundation

public struct ActionContext: Equatable, Sendable {
    public enum Origin: Sendable { case user, ai }

    public struct Target: Equatable, Sendable {
        public var role: String
        public var label: String
        public var value: String?
        public var nearby: String
        public var further = ""
        public var isCut = false
        public var isSecure: Bool
        public var isWeb: Bool
        var isOnlyABox = false
        var opensPage = false

        public init(_ role: String, _ label: String, nearby: String = "", isSecure: Bool = false, isWeb: Bool = true) {
            (self.role, self.label, self.nearby, self.isSecure, self.isWeb) = (role, label, nearby, isSecure, isWeb)
        }

        static let textRoles: Set<String> = ["text field", "text area", "search field", "combo box", "date", "time"]
        public var isText: Bool { Self.textRoles.contains(role) }
    }

    var origin: Origin
    public var place = UserRequest.Place.mac
    public var said: String
    public var app: String
    public var window = ""
    public var address: URL?
    var site: String?
    public var recipients: [String] = []
    public var isOwn = false
    public var isMacPrompt = false
    public var target: Target?
    public var focus: Target?
    public var destination: Target?
    public var defaultButton: Target?
    public var selection: Selection?
    public var keyMenu = KeyMenu.unread
    public var opening: Opening?
    public var terminalProgram: String?
    public var hasUnsavedWork: Bool?
    public var sentBefore = false
    public var hasCopied = false
    public var isCheckedByFaceID = false
    public var isLocked = false

    var thread: String { window.replacing(/\(\d+\)/, with: "").filter { $0.isLetter || $0.isNumber }.lowercased() }
    public var conversation: String { ([thread] + recipients.sorted()).joined(separator: "\n") }

    public enum KeyMenu: Equatable, Sendable { case unread, none, item([String]) }

    func named(by action: Action) -> Target? {
        switch action {
        case .select, .drag: destination ?? target
        case .key: focus ?? defaultButton
        default: target
        }
    }

    public func isAddressBar(_ box: Target) -> Bool {
        let label = Risk.split(box.label), isKnown = label.starts(with: ["address", "and", "search"]) || label.starts(with: ["smart", "search"])
        return box.isText && !box.isWeb && (isKnown || site != nil && defaultButton == nil && label.first != "find")
    }

    public func edits(with combo: KeyCombo) -> Bool { (focus?.isText == true || terminalProgram != nil) && combo.modifiers.isDisjoint(with: [.cmd, .ctrl]) }

    public struct Selection: Equatable, Sendable {
        public let name: String
        let count: Int
        public init(_ name: String, count: Int = 1) { (self.name, self.count) = (name, count) }
    }

    public static let unreadable = "someone I can’t read"

    public init(_ origin: Origin, said: String, app: String, site: String? = nil) {
        (self.origin, self.said, self.app, self.site) = (origin, said, app, site)
    }
}
