import Foundation

/// What she can see and do on the Mac. `Computer` does it for real.
public protocol Hands: Sendable {
    /// The app and window in front, as the AI reads them.
    func place() async -> String
    /// What can be used in the window in front, numbered. Throws a `Problem` or `AppLost`.
    func look() async throws -> Snapshot
    func photograph() async throws -> Photograph
    /// Both go through the safety gate.
    func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome
    func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome
}

/// What the user said or typed. Only these words can give permission, and permission to send covers one message, so
/// every action for the same request carries the same one.
public struct UserRequest: Sendable, Equatable {
    public let id: UUID
    public var said: String
    public init(_ said: String) { (id, self.said) = (UUID(), said) }
}

/// A picture of the screen for an AI.
public struct Photograph: Sendable {
    public let jpeg: Data
    public let width: Int, height: Int
    public init(jpeg: Data, width: Int, height: Int) { (self.jpeg, self.width, self.height) = (jpeg, width, height) }
}

/// The app being worked in was closed or is frozen.
public struct AppLost: Error, Equatable, Sendable {
    public let text: String
    public init(_ text: String) { self.text = text }
}

/// Why something wasn't done, in words for the user.
public struct Problem: Error, Equatable, Sendable {
    public let text: String
    public init(_ text: String) { self.text = text }
}
