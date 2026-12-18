import Foundation
import SamanthaBrain
import SamanthaCore

enum Connections {
    static func claude(_ options: Options) throws -> ClaudeBrain {
        let name = options.string("model", "haiku")
        let models: [String: ClaudeBrain.Model] = ["haiku": .haiku, "sonnet": .sonnet, "opus": .opus]
        guard let model = models[name] else { throw BenchError("Unknown model \(name)") }
        guard let thinking = ClaudeBrain.Thinking(rawValue: options.string("thinking", "off")) else {
            throw BenchError("Use --thinking off or lowEffort")
        }
        return ClaudeBrain(model: model, thinking: thinking)
    }

    static func brain(_ options: Options) throws -> (any Brain, name: String) {
        let providers: [String: Connection.Provider] = ["deepseek": .deepSeek, "openai": .openAI]
        if options.string("connection", "") == "claude" { return (try claude(options), "Claude \(options.string("model", "haiku"))") }
        guard let provider = providers[options.string("connection", "")] else { throw BenchError("Use --connection claude, deepseek or openai") }
        let connection = Connection(provider, isSmart: options.string("model", "fast") == "smart")
        return (connection.brain(), "\(provider == .deepSeek ? "DeepSeek" : "OpenAI")\(connection.isSmart ? " Smart" : "")")
    }
}

struct FakeBrain: Brain {
    let delay: Duration
    var answer = "That's a lovely question, let me think about it. I'd go with the second one."

    func prepare(instructions: String, tools: Toolset?) async throws {}
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            Task {
                try? await Task.sleep(for: delay)
                continuation.yield(.text("say \"\(answer)\"\n"))
                continuation.finish()
            }
        }
    }
    func interrupt() async {}
}

struct WatchedBrain: Brain {
    let brain: any Brain
    let log = Log()

    actor Log {
        private(set) var turns: [(input: TurnInput, asked: ContinuousClock.Instant)] = []
        private(set) var firstSentence: ContinuousClock.Instant?
        private(set) var events: [CommandStream.Event] = []
        private(set) var isDone = false
        private(set) var replies: [String] = []
        private(set) var usage = Usage()
        private var reader = CommandStream()

        func start(_ input: TurnInput) {
            turns.append((input, .now))
            replies.append("")
            (reader, firstSentence, events, isDone) = (CommandStream(), nil, [], false)
        }
        func add(_ event: BrainEvent) {
            switch event {
            case .usage(let used): usage.add(used)
            case .refused(let refusal):
                replies[replies.count - 1] += refusal.line + "\n"
                add([.refused(refusal)])
            case .text(let text):
                replies[replies.count - 1] += text
                add(reader.add(text))
            case .thinking: break
            }
        }
        func finish() { add(reader.finish()); isDone = true }
        private func add(_ new: [CommandStream.Event]) {
            events += new
            if firstSentence == nil, new.contains(where: { if case .sentence = $0 { true } else { false } }) { firstSentence = .now }
        }
    }

    func prepare(instructions: String, tools: Toolset?) async throws { try await brain.prepare(instructions: instructions, tools: tools) }
    func interrupt() async { await brain.interrupt() }
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                await log.start(input)
                do {
                    for try await event in brain.turn(input) {
                        await log.add(event)
                        continuation.yield(event)
                    }
                    await log.finish()
                    continuation.finish()
                } catch {
                    await log.finish()
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
