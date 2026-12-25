import Foundation
import SamanthaCore
import Synchronization

public enum Toolset: Equatable, Sendable {
    case mac, macAndShell
}

extension AsyncThrowingStream<BrainEvent, Error>.Continuation {
    func yield(_ events: [BrainEvent]) {
        for event in events { yield(event) }
    }
}

public struct TurnInput: Sendable {
    public struct Message: Equatable, Sendable {
        public enum Role: String, Sendable { case user, assistant }
        public let role: Role
        public let text: String
        public var screenshot: Screenshot?

        public init(_ role: Role, _ text: String, screenshot: Screenshot? = nil) {
            self.role = role
            self.text = text
            self.screenshot = screenshot
        }
    }

    public struct Screenshot: Equatable, Sendable {
        public let jpeg: Data
        public init(jpeg: Data) { self.jpeg = jpeg }
    }

    public var instructions: String
    public var history: [Message]
    public var text: String
    public var screenshot: Screenshot?
    public var needsThinking: Bool
    public var isSeeing: Bool
    public var isAside = false
    public var tools: Toolset?

    public init(
        instructions: String, history: [Message] = [], text: String, screenshot: Screenshot? = nil, needsThinking: Bool = false, tools: Toolset? = nil
    ) {
        self.needsThinking = needsThinking
        isSeeing = screenshot != nil
        self.tools = tools
        self.instructions = instructions
        self.history = history
        self.text = text
        self.screenshot = screenshot
    }

    static let longestReply = 2_048, longestThinking = 32_768

    func level(chosen: String?, of levels: [String]) -> String? { isAside ? nil : chosen ?? (needsThinking ? levels.first : nil) }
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
    public mutating func add(_ other: Usage) {
        input += other.input
        cachedInput += other.cachedInput
        output += other.output
    }

    public init(brokenOff input: TurnInput, after letters: Int) {
        let asked = input.instructions.utf8.count + input.text.utf8.count + input.history.reduce(0) { $0 + $1.text.utf8.count }
        self.init(input: asked / 4 + 1_200 * ([input.screenshot] + input.history.map(\.screenshot)).count { $0 != nil }, output: letters / 4)
    }
}

public enum BrainEvent: Equatable, Sendable {
    case thinking
    case text(String)
    case refused(CommandParser.Refusal)
    case usage(Usage)
}

public enum BrainError: Error, Equatable, Sendable {
    case offline
    case notConnected
    case keyRejected
    case limitReached(retryAfter: TimeInterval?)
    case noCredit
    case declined
    case cutOff
    case interrupted
    case unavailable
    case failed(status: Int, message: String)

    static func http(_ status: Int, message: String, retryAfter: TimeInterval?) -> BrainError {
        switch status {
        case 401: .keyRejected
        case 402: .noCredit
        case 429: .limitReached(retryAfter: retryAfter)
        case 500...: .unavailable
        default: .failed(status: status, message: message)
        }
    }

    public var mayPass: Bool {
        switch self {
        case .offline, .interrupted, .unavailable: true
        default: false
        }
    }

    static let pauseBeforeAgain = Duration.seconds(1)
}

public protocol Brain: Sendable {
    var pictureEdge: Int { get }
    var firstWordWait: Duration? { get }
    func prepare(instructions: String, tools: Toolset?) async throws
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error>
    func interrupt() async
}

extension Brain {
    public var pictureEdge: Int { ScreenMap.longEdge }
    public var firstWordWait: Duration? { nil }

    public func check() async throws {
        do {
            for try await _ in turn(TurnInput(instructions: "Reply with one word.", text: "Ready?")) {}
        } catch BrainError.cutOff, BrainError.declined {}
        try Task.checkCancellation()
    }
}

public struct NoAI: Brain {
    public init() {}
    public func prepare(instructions: String, tools: Toolset?) async throws {}
    public func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> { AsyncThrowingStream { $0.finish(throwing: BrainError.notConnected) } }
    public func interrupt() async {}
}

public final class CurrentBrain: Brain {
    private let brain: Mutex<any Brain>

    public init(_ brain: any Brain) { self.brain = Mutex(brain) }

    public func use(_ new: any Brain) { brain.withLock { $0 = new } }

    public var pictureEdge: Int { brain.withLock { $0 }.pictureEdge }
    public var firstWordWait: Duration? { brain.withLock { $0 }.firstWordWait }

    public func prepare(instructions: String, tools: Toolset?) async throws { try await brain.withLock { $0 }.prepare(instructions: instructions, tools: tools) }
    public func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> { brain.withLock { $0 }.turn(input) }
    public func interrupt() async { await brain.withLock { $0 }.interrupt() }
}
