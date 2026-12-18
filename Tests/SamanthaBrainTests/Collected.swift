import Foundation
@testable import SamanthaBrain

func collect(_ brain: some Brain, _ input: TurnInput = TurnInput(instructions: "i", text: "t")) async -> (events: [BrainEvent], error: BrainError?) {
    await collect(brain.turn(input))
}

func collect(_ stream: AsyncThrowingStream<BrainEvent, Error>) async -> (events: [BrainEvent], error: BrainError?) {
    var events: [BrainEvent] = []
    do {
        for try await event in stream { events.append(event) }
        return (events, nil)
    } catch { return (events, error as? BrainError) }
}
