import Foundation

/// One request to an AI. The parts that never change come first, so providers can cache them.
public struct TurnInput: Sendable {
    public struct Message: Equatable, Sendable {
        public enum Role: String, Sendable { case user, assistant }
        public let role: Role
        public let text: String

        public init(_ role: Role, _ text: String) {
            self.role = role
            self.text = text
        }
    }

    public struct Screenshot: Sendable {
        public let jpeg: Data
        public init(jpeg: Data) { self.jpeg = jpeg }
    }

    /// The same for every request.
    public var instructions: String
    /// Earlier turns, oldest first.
    public var history: [Message]
    /// What the user said, and what is on screen now.
    public var text: String
    public var screenshot: Screenshot?

    public init(instructions: String, history: [Message] = [], text: String, screenshot: Screenshot? = nil) {
        self.instructions = instructions
        self.history = history
        self.text = text
        self.screenshot = screenshot
    }
}

public struct Usage: Equatable, Sendable {
    public var input = 0
    public var cachedInput = 0
    public var output = 0
    public init(input: Int = 0, cachedInput: Int = 0, output: Int = 0) {
        self.input = input
        self.cachedInput = cachedInput
        self.output = output
    }
}

public enum BrainEvent: Equatable, Sendable {
    case text(String)
    case usage(Usage)
}

/// A stream that ends without an error ended normally. Anything else throws, and the unfinished line must be dropped.
public enum BrainError: Error, Equatable, Sendable {
    case offline
    /// The key or sign-in was refused.
    case signedOut
    /// The plan or rate limit was reached.
    case limitReached(retryAfter: TimeInterval?)
    case notEligible
    /// The AI declined to answer.
    case declined
    /// The reply was too long and was cut off.
    case cutOff
    case interrupted
    case unavailable
    case failed(status: Int, message: String)
}

public protocol Brain: Sendable {
    /// Opens the connection and fills the provider's cache, so the next turn starts sooner.
    func prepare(instructions: String) async throws
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error>
    func interrupt() async
}
