import Foundation

struct OpenAIBrain: Brain {
    static let base = URL(string: "https://api.openai.com/v1")!
    static let quick = "gpt-6-luna", thinking = "gpt-6.1-terra"
    static let levels = ["low", "medium", "high", "xhigh", "max"]

    private let level: String?
    private let events: EventStream
    private let key: String?
    private let runner = TurnRunner()

    init(level: String? = nil, key: String?) { self.init(level: level, events: EventStream(silence: level == nil ? 60 : 300), key: key) }

    init(level: String? = nil, events: EventStream, key: String?) { (self.level, self.events, self.key) = (level, events, key) }

    func prepare(instructions: String, tools: Toolset?) async throws {
        try await events.check(request("models"), failure: CompatibleBrain.failure)
    }

    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream(isAside: input.isAside) { continuation in
            var reply = Tools.Reply(usesTools: input.tools != nil)
            defer { continuation.yield(reply.pause()) }
            try await events.run(request("responses", body(input)), failure: CompatibleBrain.failure) { event in
                let item = event["item"] as? [String: Any] ?? [:], response = event["response"] as? [String: Any] ?? [:]
                if let spent = response["usage"] as? [String: Any] {
                    continuation.yield(reply.pause())
                    continuation.yield(.usage(Self.usage(spent)))
                }
                switch event["type"] as? String {
                case "response.output_item.added":
                    if item["type"] as? String == "reasoning" { continuation.yield(.thinking) }
                case "response.output_text.delta":
                    guard let words = event["delta"] as? String, !words.isEmpty else { break }
                    continuation.yield(reply.speak(words))
                case "response.output_item.done":
                    let isWholeCall = item["type"] as? String == "function_call" && item["status"] as? String != "incomplete"
                    let call = Tools.Call(name: item["name"] as? String ?? "", arguments: item["arguments"] as? String ?? "")
                    continuation.yield(isWholeCall ? reply.act(call) : reply.pause())
                case "response.completed": return true
                case "response.incomplete":
                    let reason = (response["incomplete_details"] as? [String: Any])?["reason"] as? String
                    throw reason == "content_filter" ? BrainError.declined : BrainError.cutOff
                case "response.refusal.delta": throw BrainError.declined
                case "response.failed": throw CompatibleBrain.named(response["error"] as? [String: Any] ?? [:], status: 200, retryAfter: nil)
                case "error": throw CompatibleBrain.named(event["error"] as? [String: Any] ?? event, status: 200, retryAfter: nil)
                default: break
                }
                return false
            }
        }
    }

    func interrupt() async { await runner.cancel() }

    func body(_ asked: TurnInput) -> [String: Any] {
        let level = asked.level(chosen: level, of: Self.levels)
        var input: [[String: Any]] = [["role": "developer", "content": asked.instructions]]
        for turn in Tools.turns(asked) {
            switch turn {
            case .assistant(let spoken, let uses):
                if !spoken.isEmpty { input.append(["role": "assistant", "content": spoken]) }
                input += uses.map { ["type": "function_call", "call_id": $0.id, "name": $0.name, "arguments": Tools.json($0.input)] }
            case .user(let text, let answers, let screenshot):
                input += answers.map { ["type": "function_call_output", "call_id": $0.id, "output": $0.result] }
                let picture = screenshot.map { ["type": "input_image", "image_url": "data:image/jpeg;base64,\($0.jpeg.base64EncodedString())"] }
                input.append(["role": "user", "content": [picture, ["type": "input_text", "text": text]].compactMap(\.self)])
            }
        }
        var body: [String: Any] = [
            "model": level == nil ? Self.quick : Self.thinking, "input": input, "stream": true, "store": false,
            "reasoning": ["effort": level ?? "none"], "max_output_tokens": level == nil ? TurnInput.longestReply : TurnInput.longestThinking,
        ]
        if let tools = asked.tools { body["tools"] = Tools.openAI(tools) }
        return body
    }

    private func request(_ path: String, _ body: [String: Any]? = nil) throws -> URLRequest {
        guard let key else { throw BrainError.notConnected }
        return try EventStream.request(Self.base.appending(path: path), body, key: key)
    }

    private static func usage(_ spent: [String: Any]) -> Usage {
        let cached = (spent["input_tokens_details"] as? [String: Any])?["cached_tokens"]
        return Usage(input: spent["input_tokens"] as? Int ?? 0, cachedInput: cached as? Int ?? 0, output: spent["output_tokens"] as? Int ?? 0)
    }
}
