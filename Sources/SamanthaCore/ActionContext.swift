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

        public init(_ role: String, _ label: String, nearby: String = "", isSecure: Bool = false, isWeb: Bool = true) {
            (self.role, self.label, self.nearby, self.isSecure, self.isWeb) = (role, label, nearby, isSecure, isWeb)
        }

        static let textRoles: Set<String> = ["text field", "text area", "search field", "combo box", "date", "time"]
        public var isText: Bool { Self.textRoles.contains(role) }
    }

    public var origin: Origin
    public var said: String
    public var app: String
    public var site: String?
    public var recipients: [String] = []
    public var target: Target?
    public var focus: Target?
    public var destination: Target?
    public var defaultButton: Target?
    public var selection: Selection?
    public var opening: Opening?
    public var terminalProgram: String?
    public var hasUnsavedWork: Bool?
    public var hasSent = false

    public struct Selection: Equatable, Sendable {
        public let name: String
        public let count: Int
        public init(_ name: String, count: Int = 1) { (self.name, self.count) = (name, count) }
    }

    public static let unreadable = "someone I can’t read"

    public init(_ origin: Origin, said: String, app: String, site: String? = nil) {
        (self.origin, self.said, self.app, self.site) = (origin, said, app, site)
    }
}
