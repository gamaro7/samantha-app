import Foundation
import SamanthaApp
import SamanthaBrain
import SamanthaCore

enum Connections {
    static func savedKey(_ provider: Connection.Provider) throws -> String {
        guard let settings = UserDefaults(suiteName: Samantha.identifier), let key = SavedKeys(settings: settings, folder: Samantha.folder).key(for: Connection(provider)) else {
            throw BenchError("No key yet. Enter it in Samantha's AI settings")
        }
        return key
    }

    static func localModel(_ options: Options) throws -> LocalModel {
        let model = LocalModel(server: URL(string: options.string("server", LocalModel.ollama.absoluteString)) ?? LocalModel.ollama, name: options.string("model", ""))
        guard !model.name.isEmpty else { throw BenchError("Use --connection local --model NAME [--server URL]") }
        return model
    }

    private static let providers: [String: Connection.Provider] = ["claude": .claude, "deepseek": .deepSeek, "openai": .openAI]

    static func server(_ options: Options) -> URL? { providers[options.string("connection", "")].map { Connection($0).server } }

    static func brain(_ options: Options) async throws -> (any Brain, name: String) {
        let chosen = options.string("connection", ""), thinking = options.string("thinking", "off"), level = thinking == "off" ? nil : thinking
        if chosen == "fake" {
            let delay = options.int("delay", 600)
            return (FakeBrain(delay: .milliseconds(delay)), "fake AI, \(delay) ms")
        }
        var local = chosen == "local" ? try localModel(options) : nil
        if let model = local { local?.levels = await LocalTrial.levels(of: model) }
        guard let provider = local == nil ? providers[chosen] : .local else { throw BenchError("Use --connection claude, deepseek, openai, local or fake") }
        let connection = Connection(provider, level: level, local: local)
        guard connection.level == level else { throw BenchError("Use --thinking with \((["off"] + connection.levels).joined(separator: ", "))") }
        let temperature = Double(options.string("temperature", ""))
        guard temperature == nil || provider == .deepSeek && level == nil else { throw BenchError("--temperature is only sent to DeepSeek with thinking off") }
        return (
            connection.brain(key: provider == .local ? nil : try savedKey(provider), temperature: temperature),
            "\(local?.name ?? provider.name), thinking \(thinking)\(temperature.map { ", temperature \($0)" } ?? "")"
        )
    }
}

struct FakeBrain: Brain {
    let delay: Duration
    private let next: @Sendable () async -> String

    init(delay: Duration, answer: String = "That's a lovely question, let me think about it. I'd go with the second one.") {
        self.init(delay: delay, replies: ["say \"\(answer)\"\n"])
    }
    init(delay: Duration = .zero, replies: [String]) {
        let script = Script(replies)
        self.init(delay: delay) { await script.take() }
    }
    init(delay: Duration = .zero, next: @escaping @Sendable () async -> String) { (self.delay, self.next) = (delay, next) }

    private actor Script {
        private let replies: [String]
        private var next = 0
        init(_ replies: [String]) { self.replies = replies }
        func take() -> String {
            defer { next += 1 }
            return replies[next % replies.count]
        }
    }

    func prepare(instructions: String, tools: Toolset?) async throws {}
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            Task {
                try? await Task.sleep(for: delay)
                continuation.yield(.text(await next()))
                continuation.finish()
            }
        }
    }
    func interrupt() async {}
}

struct LedBrain: Brain {
    private let steps: Steps, brain: any Brain
    var pictureEdge: Int { brain.pictureEdge }
    var firstWordWait: Duration? { brain.firstWordWait }

    private actor Steps {
        private var left: [String]
        init(_ steps: [String]) { left = steps }
        func next() -> String? { left.isEmpty ? nil : left.removeFirst() }
    }

    init(by steps: [String], then brain: any Brain) { (self.steps, self.brain) = (Steps(steps), brain) }

    func prepare(instructions: String, tools: Toolset?) async throws { try await brain.prepare(instructions: instructions, tools: tools) }
    func interrupt() async { await brain.interrupt() }
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if let step = await steps.next() { continuation.yield(.text(step + "\n")) } else { for try await event in brain.turn(input) { continuation.yield(event) } }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

struct WatchedBrain: Brain {
    let brain: any Brain
    var endsAfterAStep = false
    let log = Log()
    var pictureEdge: Int { brain.pictureEdge }
    var firstWordWait: Duration? { brain.firstWordWait }

    actor Log {
        private(set) var turns: [(input: TurnInput, asked: ContinuousClock.Instant)] = []
        private(set) var firstSentence: ContinuousClock.Instant?
        private(set) var events: [CommandStream.Event] = []
        private(set) var isDone = false
        private(set) var replies: [String] = []
        private(set) var usage = Usage(), longestReply = 0
        private(set) var waits: [Double] = []
        private(set) var errors: [BrainError] = []
        private var reader = CommandStream()

        func start(_ input: TurnInput) {
            turns.append((input, .now))
            replies.append("")
            (reader, firstSentence, events, isDone) = (CommandStream(), nil, [], false)
        }
        func add(_ event: BrainEvent) {
            switch event {
            case .usage(let used):
                usage.add(used)
                longestReply = max(longestReply, used.output)
            case .refused(let refusal):
                replies[replies.count - 1] += refusal.line + "\n"
                add([.refused(refusal)])
            case .text(let text):
                if replies[replies.count - 1].isEmpty, let asked = turns.last?.asked { waits.append(asked.millisecondsToNow) }
                replies[replies.count - 1] += text
                add(reader.add(text))
            case .thinking: break
            }
        }
        var hasStep: Bool { events.contains { if case .action(let action) = $0 { action.line != "look" && !action.line.hasPrefix("say ") } else { false } } }
        func finish() { add(reader.finish()); isDone = true }
        func fail(_ error: any Error) {
            if let error = error as? BrainError { errors.append(error) }
            if replies.last?.isEmpty == true { replies.removeLast() }
            finish()
        }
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
                if endsAfterAStep, await log.hasStep {
                    continuation.yield(.text(Action.done("Okay.").line + "\n"))
                    return continuation.finish()
                }
                await log.start(input)
                do {
                    for try await event in brain.turn(input) {
                        await log.add(event)
                        continuation.yield(event)
                    }
                    await log.finish()
                    continuation.finish()
                } catch {
                    await log.fail(error)
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
