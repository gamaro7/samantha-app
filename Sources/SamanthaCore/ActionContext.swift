import Foundation

/// Everything the gate knows about the moment an action would run. All of it is read from the screen and from the
/// user's own words. Nothing in it comes from the AI.
public struct ActionContext: Equatable, Sendable {
    public enum Origin: Sendable { case user, ai }

    /// A control on screen. For a click on the text inside a button, this is the button.
    public struct Target: Equatable, Sendable {
        /// A plain word such as `button` or `text field`, as in `Snapshot`.
        public var role: String
        public var label: String
        /// What is written in it. Only needed for address fields.
        public var value: String?
        /// The text around it in the same dialog or group, without the names of other buttons.
        public var nearby: String
        /// The text further out. It only matters for buttons that say little themselves, such as "Continue".
        public var further = ""
        /// Not all of that text could be read.
        public var isCut = false
        public var isSecure: Bool
        /// Drawn by a web page, where even a plain text can be a button.
        public var isWeb: Bool

        public init(_ role: String, _ label: String, nearby: String = "", isSecure: Bool = false, isWeb: Bool = true) {
            (self.role, self.label, self.nearby, self.isSecure, self.isWeb) = (role, label, nearby, isSecure, isWeb)
        }

        static let textRoles: Set<String> = ["text field", "text area", "search field", "combo box", "date", "time"]
        public var isText: Bool { Self.textRoles.contains(role) }
    }

    public var origin: Origin
    /// What the user said or typed for this request.
    public var said: String
    public var app: String
    /// The host of the page in front, such as `mail.google.com`.
    public var site: String?
    /// Who a message here would go to: the open conversation, or the "To" field. All of them.
    public var recipients: [String] = []
    /// What the action names, or what is under the point it clicks.
    public var target: Target?
    /// Where keys and the clipboard go.
    public var focus: Target?
    /// Where a drag ends, or the option `select` would choose.
    public var destination: Target?
    /// The button that Return presses here: the dialog's default button, or the one that sends the form or message.
    public var defaultButton: Target?
    /// What "delete" would delete.
    public var selection: Selection?
    /// What `open` names, or the file that a double click would open.
    public var opening: Opening?
    /// What runs in the terminal tab that gets the keys, the text or the drop: `zsh`, `grok`. Empty when it can't be
    /// read, nil outside terminals.
    public var terminalProgram: String?
    /// Nil when the app doesn't say.
    public var hasUnsavedWork: Bool?
    /// The user said to send one thing, and it has been sent.
    public var hasSent = false
    /// The user switched on `run` in Settings.
    public var mayRunCommands = false

    public struct Selection: Equatable, Sendable {
        /// The first thing that is selected.
        public let name: String
        public let count: Int
        public init(_ name: String, count: Int = 1) { (self.name, self.count) = (name, count) }
    }

    /// Stands for someone whose name can't be read. Nobody is called this, so it always asks.
    public static let unreadable = "someone I can’t read"

    public init(_ origin: Origin, said: String, app: String, site: String? = nil) {
        (self.origin, self.said, self.app, self.site) = (origin, said, app, site)
    }
}
