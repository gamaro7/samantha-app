import Foundation

public protocol Hands: Sendable {
    func prepare() async
    func answer() async -> AssistantAnswer?
    func place() async -> String
    func settle() async -> String?
    func look() async throws -> Snapshot
    func photograph(longEdge: Int) async throws -> Photograph
    func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome
    func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome
}

extension Hands {
    public func prepare() async {}
    public func settle() async -> String? { nil }
    public func answer() async -> AssistantAnswer? { nil }
}

public struct AssistantAnswer: Equatable, Sendable {
    public let name: String, text: String
    public init(name: String, text: String) { (self.name, self.text) = (name, text) }
}

public struct UserRequest: Sendable, Equatable {
    public enum Place: Sendable { case mac, phone }

    public let id: UUID
    public private(set) var place: Place
    public private(set) var said: String
    public private(set) var order: String
    public init(_ said: String, from place: Place = .mac) { (id, self.place, self.said, order) = (UUID(), place, said, said) }

    public mutating func isAlso(from other: Place) { if other == .phone { place = .phone } }

    public mutating func add(_ words: String, isExtra: Bool = false) {
        said += "\n" + words
        if Question.goesOn(words) { return }
        order = isExtra && !Question.turns(words) || Risk.mentionsMoney(order) ? order + "\n" + words : words
    }
}

public struct Photograph: Sendable {
    public let jpeg: Data
    public let width: Int, height: Int
    public init(jpeg: Data, width: Int, height: Int) { (self.jpeg, self.width, self.height) = (jpeg, width, height) }
}

public struct AppLost: Error, Equatable, Sendable {
    public let text: String
    public init(_ text: String) { self.text = text }
}

public struct Problem: Error, Equatable, Sendable {
    public let text: String
    public init(_ text: String) { self.text = text }

    public static let moved = Problem("What is at that spot keeps changing, so I left it.")
    public static func notASlider(_ number: Int) -> Problem { Problem("#\(number) isn't a slider. Press or drag it instead.") }
}
