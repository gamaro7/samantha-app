import Foundation

/// Claude by API key. Plain HTTP, because there is no official Swift SDK.
public struct ClaudeBrain: Brain {
    public enum Model: String, CaseIterable, Sendable {
        case haiku = "claude-haiku-5-5"
        case sonnet = "claude-sonnet-5-5"
        case opus = "claude-opus-5-5"

        var smarter: Model { self == .haiku ? .sonnet : .opus }
    }

    public enum Thinking: String, CaseIterable, Sendable {
        /// Off where the model allows it. Opus always thinks, so it uses low effort.
        case off
        case lowEffort
    }

    /// Where the key is kept in the Keychain.
    public static let keyAccount = "claude-api-key"

    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private static let version = "2026-10-21"
    static let maxReplyTokens = 2_048

    private let key: @Sendable () throws -> String
    private let model: Model
    private let thinking: Thinking
    private let events: EventStream
    private let runner = TurnRunner()

    public init(model: Model = .haiku, thinking: Thinking = .off, key: @escaping @Sendable () throws -> String) {
        self.init(model: model, thinking: thinking, events: EventStream(), key: key)
    }

    /// Uses the key the user saved.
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

    public func prepare(instructions: String) async throws {
        // Zero reply tokens: opens the connection and caches the instructions. It can't be a streaming request.
        var body = self.body(TurnInput(instructions: instructions, text: "Ready?"))
        body["max_tokens"] = 0
        body["stream"] = nil
        do {
            let (data, response) = try await events.session.data(for: request(body))
            guard let http = response as? HTTPURLResponse else { throw BrainError.unavailable }
            if http.statusCode != 200 { throw Self.failure(http.statusCode, data, http) }
        } catch let error as URLError {
            throw EventStream.translate(error)
        }
    }

    public func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream { continuation in
            var usage = Usage()
            try await events.run(request(body(input)), failure: Self.failure) { event in
                switch event["type"] as? String {
                case "message_start":
                    let start = (event["message"] as? [String: Any])?["usage"] as? [String: Any] ?? [:]
                    usage.cachedInput = start["cache_read_input_tokens"] as? Int ?? 0
                    usage.input = (start["input_tokens"] as? Int ?? 0) + usage.cachedInput
                        + (start["cache_creation_input_tokens"] as? Int ?? 0)
                case "content_block_start":
                    if (event["content_block"] as? [String: Any])?["type"] as? String == "thinking" { continuation.yield(.thinking) }
                case "content_block_delta":
                    if let delta = event["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
                        let text = delta["text"] as? String {
                        continuation.yield(.text(text))
                    }
                case "message_delta":
                    usage.output = (event["usage"] as? [String: Any])?["output_tokens"] as? Int ?? usage.output
                    switch (event["delta"] as? [String: Any])?["stop_reason"] as? String {
                    case "refusal": continuation.yield(.usage(usage)); throw BrainError.declined
                    case "max_tokens": continuation.yield(.usage(usage)); throw BrainError.cutOff
                    default: break
                    }
                case "message_stop":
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

    // MARK: - Request

    func body(_ input: TurnInput) -> [String: Any] {
        var content: [[String: Any]] = []
        if let screenshot = input.screenshot {
            content.append([
                "type": "image",
                // A resized image would shift every position Claude gives, so refuse it instead.
                "transformations": ["oversized_image": "error"],
                "source": ["type": "base64", "media_type": "image/jpeg", "data": screenshot.jpeg.base64EncodedString()],
            ])
        }
        content.append(["type": "text", "text": input.text])
        var messages: [[String: Any]] = input.history.map { ["role": $0.role.rawValue, "content": $0.text] }
        messages.append(["role": "user", "content": content])

        let model = input.isSmart ? model.smarter : model
        var body: [String: Any] = [
            "model": model.rawValue,
            "max_tokens": Self.maxReplyTokens,
            "stream": true,
            "system": [["type": "text", "text": input.instructions, "cache_control": ["type": "ephemeral"]] as [String: Any]],
            "messages": messages,
        ]
        switch (thinking, model) {
        case (.off, .haiku): body["thinking"] = ["type": "disabled"]
        case (.off, .sonnet): body["thinking"] = ["type": "between_tools"]
        case (.off, .opus), (.lowEffort, _): break
        }
        body["output_config"] = ["effort": "low"]
        return body
    }

    private func request(_ body: [String: Any]) throws -> URLRequest {
        try EventStream.post(
            Self.endpoint, body, headers: ["x-api-key": key(), "anthropic-version": Self.version])
    }

    static func failure(_ status: Int, _ body: Data, _ response: HTTPURLResponse) -> BrainError {
        let error = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["error"] as? [String: Any]
        let message = error?["message"] as? String ?? ""
        switch status {
        case 401, 403: return .signedOut
        case 402: return .noCredit
        case 400 where message.contains("credit balance"): return .noCredit
        case 429: return .limitReached(retryAfter: EventStream.retryAfter(response))
        case 500...: return .unavailable
        default: return .failed(status: status, message: message)
        }
    }

    static func streamError(_ error: [String: Any]) -> BrainError {
        switch error["type"] as? String {
        case "authentication_error", "permission_error": .signedOut
        case "billing_error": .noCredit
        case "rate_limit_error": .limitReached(retryAfter: nil)
        case "overloaded_error", "api_error", "timeout_error": .unavailable
        default: .failed(status: 200, message: error["message"] as? String ?? "")
        }
    }
}
