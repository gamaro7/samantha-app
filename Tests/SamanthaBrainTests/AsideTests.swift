import Foundation
import SamanthaCore
import Testing
@testable import SamanthaBrain

private actor Asked {
    var inputs: [TurnInput] = [], interrupts = 0
    func add(_ input: TurnInput) { inputs.append(input) }
    func interrupt() { interrupts += 1 }
}

private struct ShortBrain: Brain {
    let asked = Asked(), events: [BrainEvent], error: BrainError?, isEndless: Bool
    init(_ events: [BrainEvent], error: BrainError? = nil, isEndless: Bool = false) { (self.events, self.error, self.isEndless) = (events, error, isEndless) }
    func prepare(instructions: String, tools: Toolset?) async throws {}
    func interrupt() async { await asked.interrupt() }
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                await asked.add(input)
                for event in events { continuation.yield(event) }
                if isEndless { try? await Task.sleep(for: .seconds(86_400)) }
                continuation.finish(throwing: error)
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

@Suite struct AsideTests {
    private func ask(_ brain: ShortBrain, within limit: Duration = .seconds(86_400)) async -> (answer: String?, used: Usage) {
        await brain.askAside("Go ahead, please", instructions: "Answer yes or no.", within: limit)
    }

    @Test func aQuestionAsideStandsAloneAndGetsOneAnswer() async throws {
        let brain = ShortBrain([.thinking, .text("y"), .text("es"), .usage(Usage(input: 90, output: 2))])
        let result = await ask(brain)
        #expect(result.answer == "yes")
        #expect(result.used == Usage(input: 90, output: 2))
        let input = try #require(await brain.asked.inputs.first)
        #expect(await brain.asked.inputs.count == 1)
        #expect((input.instructions, input.text) == ("Answer yes or no.", "Go ahead, please"))
        #expect(input.isAside && input.history.isEmpty && input.tools == nil && !input.isSmart)
    }

    @Test(arguments: [
        ShortBrain([]), ShortBrain([.thinking]), ShortBrain([], error: .notConnected), ShortBrain([.text("yes")], error: .cutOff), ShortBrain([.text("yes")], error: .declined),
    ])
    fileprivate func anAnswerThatIsNotWholeIsNoAnswer(_ brain: ShortBrain) async { #expect(await ask(brain).answer == nil) }

    @Test func anAnswerThatBreaksOffStillCounts() async { #expect(await ask(ShortBrain([.text("yes")], error: .cutOff)).used.input > 0) }

    @Test func anAnswerThatTakesTooLongIsNoAnswer() async {
        let silent = ShortBrain([], isEndless: true), stuck = ShortBrain([.text("yes")], isEndless: true)
        #expect(await ask(silent, within: .milliseconds(50)).answer == nil)
        #expect(await ask(stuck, within: .milliseconds(50)).answer == nil)
        #expect(await silent.asked.interrupts + stuck.asked.interrupts == 0, "The reply it comes from goes on")
    }

    @Test func aQuestionAsideEndsWithTheTaskThatAskedIt() async throws {
        let brain = ShortBrain([.text("yes")], isEndless: true)
        let asking = Task { await ask(brain).answer }
        while await brain.asked.inputs.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        asking.cancel()
        #expect(await asking.value == nil)
    }

    @Test func aQuestionAsideLeavesTheReplyItComesFromRunning() async throws {
        let runner = TurnRunner()
        func reply(isAside: Bool, _ words: String, after wait: Duration) -> AsyncThrowingStream<BrainEvent, Error> {
            runner.stream(isAside: isAside) {
                try await Task.sleep(for: wait)
                $0.yield(.text(words))
            }
        }
        func read(_ stream: AsyncThrowingStream<BrainEvent, Error>) -> Task<[BrainEvent], Never> { Task { await collect(stream).events } }
        let reply1 = read(reply(isAside: false, "press #2", after: .milliseconds(300)))
        try await Task.sleep(for: .milliseconds(50))
        let aside = read(reply(isAside: true, "does: Play it", after: .zero))
        #expect(await aside.value == [.text("yes")])
        #expect(await reply1.value == [.text("press #2")])
        let cut = read(reply(isAside: false, "press #3", after: .milliseconds(300)))
        try await Task.sleep(for: .milliseconds(50))
        let next = read(reply(isAside: false, "press #4", after: .zero))
        #expect(await cut.value.isEmpty, "A new turn still ends the one before")
        #expect(await next.value == [.text("press #4")])
    }
}
