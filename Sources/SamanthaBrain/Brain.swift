import Foundation
import Synchronization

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
    /// The quick model didn't manage, so the stronger one of the same connection takes this.
    public var isSmart: Bool

    public init(instructions: String, history: [Message] = [], text: String, screenshot: Screenshot? = nil, isSmart: Bool = false) {
        self.isSmart = isSmart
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

extension Usage {
    /// About what an answer cost that was broken off, because providers only say it at the end. A token is about four
    /// letters, and a picture of the screen about 1,200 tokens.
    public init(brokenOff input: TurnInput, after letters: Int) {
        let asked = input.instructions.utf8.count + input.text.utf8.count + input.history.reduce(0) { $0 + $1.text.utf8.count }
        self.init(input: asked / 4 + (input.screenshot == nil ? 0 : 1_200), output: letters / 4)
    }
}

public enum BrainEvent: Equatable, Sendable {
    /// It is working on the answer. What it thinks is never shown or kept.
    case thinking
    case text(String)
    case usage(Usage)
}

/// A stream that ends without an error ended normally. Anything else throws, and the unfinished line must be dropped.
public enum BrainError: Error, Equatable, Sendable {
    case offline
    /// There is no key and no sign-in yet.
    case notConnected
    /// The key or sign-in was refused.
    case signedOut
    /// The plan or rate limit was reached.
    case limitReached(retryAfter: TimeInterval?)
    /// The account with the provider has run out of money.
    case noCredit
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

extension Brain {
    /// One small request, so that a wrong key, an empty account or a misspelled model is noticed right away.
    public func check() async throws {
        do {
            for try await _ in turn(TurnInput(instructions: "Reply with one word.", text: "Ready?")) {}
        } catch BrainError.cutOff, BrainError.declined {}  // It did answer.
        try Task.checkCancellation()
    }
}

/// The AI in use. It can be exchanged while the conversation goes on.
public final class CurrentBrain: Brain {
    private let brain: Mutex<any Brain>

    public init(_ brain: any Brain) { self.brain = Mutex(brain) }

    public func use(_ new: any Brain) { brain.withLock { $0 = new } }

    public func prepare(instructions: String) async throws { try await brain.withLock { $0 }.prepare(instructions: instructions) }
    public func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> { brain.withLock { $0 }.turn(input) }
    public func interrupt() async { await brain.withLock { $0 }.interrupt() }
}
