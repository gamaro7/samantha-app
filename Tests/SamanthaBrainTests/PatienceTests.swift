import Foundation
import SamanthaCore
import Testing
@testable import SamanthaBrain

private actor Attempts {
    var left: [(events: [BrainEvent], error: BrainError?)]
    var made = 0
    init(_ attempts: [(events: [BrainEvent], error: BrainError?)]) { left = attempts }
    func next() -> (events: [BrainEvent], error: BrainError?) {
        made += 1
        return left.isEmpty ? ([], nil) : left.removeFirst()
    }
}

private struct FlakyBrain: Brain {
    let attempts: Attempts
    func prepare(instructions: String, tools: Toolset?) async throws {}
    func interrupt() async {}
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            Task {
                let attempt = await attempts.next()
                for event in attempt.events { continuation.yield(event) }
                continuation.finish(throwing: attempt.error)
            }
        }
    }
}

private func play(_ attempts: [(events: [BrainEvent], error: BrainError?)]) async -> (events: [BrainEvent], error: BrainError?, made: Int, took: Duration) {
    let recorded = Attempts(attempts), start = ContinuousClock.now
    let result = await collect(FlakyBrain(attempts: recorded).turn(TurnInput(instructions: "i", text: "t"), patience: .seconds(86_400)))
    return (result.events, result.error, await recorded.made, .now - start)
}

@Suite struct PatienceTests {
    @Test(arguments: [BrainError.interrupted, .unavailable, .offline])
    func aRequestThatFailsBeforeItsFirstWordIsMadeOnceMore(_ failure: BrainError) async {
        let result = await play([([], failure), ([.text("say \"Hi.\"")], nil)])
        #expect(result.events == [.text("say \"Hi.\"")])
        #expect(result.error == nil)
        #expect(result.made == 2)
        #expect(result.took >= BrainError.pauseBeforeAgain)
    }

    @Test func aSecondFailureInARowIsShown() async {
        let result = await play([([], .interrupted), ([], .unavailable), ([.text("never")], nil)])
        #expect(result.events.isEmpty)
        #expect(result.error == .unavailable)
        #expect(result.made == 2)
    }

    @Test func aRequestThatBrokeOffAfterItsFirstWordIsNotMadeAgain() async {
        let result = await play([([.text("say \"Hel")], .interrupted), ([.text("say \"Hello.\"")], nil)])
        #expect(result.events == [.text("say \"Hel")])
        #expect(result.error == .interrupted)
        #expect(result.made == 1)
    }

    @Test func noRequestIsMadeAgainOnceNobodyWaitsForIt() async throws {
        let attempts = Attempts([([], .interrupted), ([.text("never")], nil)])
        let (pauses, paused) = AsyncStream.makeStream(of: Duration.self)
        let clock = Timekeeper(now: { .now }) {
            if $0 == BrainError.pauseBeforeAgain { paused.yield($0) }
            try await Task.sleep(for: .seconds(86_400))
        }
        let reading = Task { await collect(FlakyBrain(attempts: attempts).turn(TurnInput(instructions: "i", text: "t"), patience: .seconds(86_400), clock: clock)) }
        for await _ in pauses { break }
        reading.cancel()
        _ = await reading.value
        try await Task.sleep(for: .milliseconds(200))
        #expect(await attempts.made == 1)
    }

    @Test(arguments: [
        BrainError.notConnected, .keyRejected, .noCredit, .limitReached(retryAfter: 60), .declined, .cutOff, .failed(status: 400, message: "bad"),
    ])
    func aProblemThatWontPassByItselfIsShownStraightAway(_ problem: BrainError) async {
        let result = await play([([], problem), ([.text("never")], nil)])
        #expect(result.error == problem)
        #expect(result.made == 1)
    }
}
