import Foundation

public struct ClaudeBrain: Brain {
    public enum Model: String, CaseIterable, Sendable {
        case haiku = "claude-haiku-5-5"
        case sonnet = "claude-sonnet-5-5"
        case opus = "claude-opus-5-5"

        var smarter: Model { self == .haiku ? .sonnet : .opus }
    }

    public enum Thinking: String, CaseIterable, Sendable {
        case off
        case lowEffort
    }

    public static let keyAccount = "claude-api-key"

    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private static let version = "2026-10-21"
    private static let fallbackBeta = "server-side-fallback-2026-07-01"
    static let maxReplyTokens = 2_048

    private let key: @Sendable () throws -> String
    private let model: Model
    private let thinking: Thinking
    private let events: EventStream
    private let runner = TurnRunner()

    public init(model: Model = .haiku, thinking: Thinking = .off, key: @escaping @Sendable () throws -> String) {
        self.init(model: model, thinking: thinking, events: EventStream(), key: key)
    }

    public init(model: Model = .haiku, thinking: Thinking = .off, keychain: Keychain = Keychain()) {
        self.init(model: model, thinking: thinking) {
            guard let key = try keychain.key(Self.keyAccount) else { throw BrainError.notConnected }
            return key
        }
    }

    init(model: Model, thinking: Thinking, events: EventStream, key: @escaping @Sendable () throws -> String) {
        self.model = model
        self.thinking = thinking
        self.events = events
        self.key = key
    }

    public func prepare(instructions: String, tools: Toolset?) async throws {
        var body = self.body(TurnInput(instructions: instructions, text: "Ready?", tools: tools))
        body["max_tokens"] = 0
        body["stream"] = nil
        try await events.check(request(body), failure: Self.failure)
    }

    public func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream { continuation in
            var usage = Usage(), reply = Tools.Reply(usesTools: input.tools != nil), calls: [Int: Tools.Call] = [:]
            defer { continuation.yield(reply.pause()) }
            try await events.run(request(body(input)), failure: Self.failure) { event in
                let index = event["index"] as? Int ?? 0
                switch event["type"] as? String {
                case "message_start":
                    let start = (event["message"] as? [String: Any])?["usage"] as? [String: Any] ?? [:]
                    usage.cachedInput = start["cache_read_input_tokens"] as? Int ?? 0
                    usage.input = (start["input_tokens"] as? Int ?? 0) + usage.cachedInput
                        + (start["cache_creation_input_tokens"] as? Int ?? 0)
                case "content_block_start":
                    let block = event["content_block"] as? [String: Any] ?? [:]
                    switch block["type"] as? String {
                    case "thinking": continuation.yield(.thinking)
                    case "tool_use": calls[index] = Tools.Call(name: block["name"] as? String ?? "")
                    default: break
                    }
                case "content_block_delta":
                    let delta = event["delta"] as? [String: Any] ?? [:]
                    switch delta["type"] as? String {
                    case "text_delta":
                        guard let text = delta["text"] as? String, !text.isEmpty else { break }
                        continuation.yield(reply.speak(text))
                    case "input_json_delta":
                        calls[index]?.arguments += delta["partial_json"] as? String ?? ""
                    default: break
                    }
                case "content_block_stop":
                    continuation.yield(calls.removeValue(forKey: index).map { reply.act($0) } ?? reply.pause())
                case "message_delta":
                    usage.output = (event["usage"] as? [String: Any])?["output_tokens"] as? Int ?? usage.output
                    switch (event["delta"] as? [String: Any])?["stop_reason"] as? String {
                    case "refusal": continuation.yield(.usage(usage)); throw BrainError.declined
                    case "max_tokens": continuation.yield(.usage(usage)); throw BrainError.cutOff
                    default: break
                    }
                case "message_stop":
                    continuation.yield(reply.pause())
                    continuation.yield(.usage(usage))
                    return true
                case "error":
                    throw Self.streamError(event["error"] as? [String: Any] ?? [:])
                default: break
                }
                return false
            }
        }
    }

    public func interrupt() async { await runner.cancel() }

    func body(_ input: TurnInput) -> [String: Any] {
        var messages: [[String: Any]] = []
        let turns = Tools.turns(input)
        for (index, turn) in turns.enumerated() {
            switch turn {
            case .assistant(let spoken, let uses):
                let said: [[String: Any]] = spoken.isEmpty ? [] : [["type": "text", "text": spoken]]
                messages.append(["role": "assistant", "content": said + uses.map { ["type": "tool_use", "id": $0.id, "name": $0.name, "input": $0.input] }])
            case .user(let text, let answers):
                var content: [[String: Any]] = answers.map { ["type": "tool_result", "tool_use_id": $0.id, "content": $0.result] }
                if index == turns.count - 1, let screenshot = input.screenshot {
                    content.append([
                        "type": "image",
                        "transformations": ["oversized_image": "error"],
                        "source": ["type": "base64", "media_type": "image/jpeg", "data": screenshot.jpeg.base64EncodedString()],
                    ])
                }
                content.append(["type": "text", "text": text])
                messages.append(["role": "user", "content": content])
            }
        }

        let model = input.isSmart ? model.smarter : model
        var body: [String: Any] = [
            "model": model.rawValue,
            "max_tokens": Self.maxReplyTokens,
            "stream": true,
            "system": [["type": "text", "text": input.instructions, "cache_control": ["type": "ephemeral"]] as [String: Any]],
            "messages": messages,
        ]
        if let tools = input.tools { body["tools"] = Tools.anthropic(tools) }
        switch (thinking, model) {
        case (.off, .haiku): body["thinking"] = ["type": "disabled"]
        case (.off, .sonnet): body["thinking"] = ["type": "between_tools"]
        case (.off, .opus), (.lowEffort, _): break
        }
        body["output_config"] = ["effort": "low"]
        if model != .haiku { body["fallbacks"] = "default" }
        return body
    }

    private func request(_ body: [String: Any]) throws -> URLRequest {
        var headers = ["x-api-key": try key(), "anthropic-version": Self.version]
        if body["fallbacks"] != nil { headers["anthropic-beta"] = Self.fallbackBeta }
        return try EventStream.post(Self.endpoint, body, headers: headers)
    }

    static func failure(_ status: Int, _ body: Data, _ response: HTTPURLResponse) -> BrainError {
        let error = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["error"] as? [String: Any]
        let message = error?["message"] as? String ?? ""
        switch status {
        case 401, 403: return .keyRejected
        case 402: return .noCredit
        case 400 where message.contains("credit balance"): return .noCredit
        case 429: return .limitReached(retryAfter: EventStream.retryAfter(response))
        case 500...: return .unavailable
        default: return .failed(status: status, message: message)
        }
    }

    static func streamError(_ error: [String: Any]) -> BrainError {
        switch error["type"] as? String {
        case "authentication_error", "permission_error": .keyRejected
        case "billing_error": .noCredit
        case "rate_limit_error": .limitReached(retryAfter: nil)
        case "overloaded_error", "api_error", "timeout_error": .unavailable
        default: .failed(status: 200, message: error["message"] as? String ?? "")
        }
    }
}
