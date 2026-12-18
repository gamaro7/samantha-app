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

    static func compatible(_ options: Options) throws -> (any Brain, name: String) {
        let asked = options.string("connection", "deepseek")
        var connection = Connection(asked == "deepseek" ? .deepSeek : .other)
        connection.isSmart = options.string("model", "fast") == "smart"
        if connection.provider == .other, asked == "server" {
            connection.address = options.string("address", "localhost:11434")
            (connection.model, connection.smartModel) = (options.string("model", ""), "")
            connection.isSmart = false
        }
        return (try connection.brain(), connection.provider == .deepSeek ? "DeepSeek" : connection.model)
    }

    static func chatGPT(_ options: Options) async throws -> (ChatGPTBrain, model: String) {
        let account = ChatGPTAccount()
        let models = try await ChatGPTBrain.models(for: account)
        print("Models on this plan: \(models.map(\.id).joined(separator: ", "))")
        let asked = options.string("model", "")
        guard let model = asked.isEmpty ? ChatGPTBrain.pick(from: models, isSmart: false) : models.first(where: { $0.id == asked })
        else { throw BenchError("No such model on this plan") }
        return (ChatGPTBrain(account: account, model: model.id), model.id)
    }
}

struct FakeBrain: Brain {
    let delay: Duration
    var answer = "That's a lovely question, let me think about it. I'd go with the second one."

    func prepare(instructions: String) async throws {}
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
        private var reader = CommandStream()

        func start(_ input: TurnInput) {
            turns.append((input, .now))
            (reader, firstSentence, events, isDone) = (CommandStream(), nil, [], false)
        }
        func add(_ event: BrainEvent) { if case .text(let text) = event { add(reader.add(text)) } }
        func finish() { add(reader.finish()); isDone = true }
        private func add(_ new: [CommandStream.Event]) {
            events += new
            if firstSentence == nil, new.contains(where: { if case .sentence = $0 { true } else { false } }) { firstSentence = .now }
        }
    }

    func prepare(instructions: String) async throws { try await brain.prepare(instructions: instructions) }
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
