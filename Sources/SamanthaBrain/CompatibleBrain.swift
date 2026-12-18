import Foundation

public struct CompatibleBrain: Brain {
    public struct Server: Equatable, Sendable {
        enum Dialect: Sendable { case deepSeek, openAI }

        let base: URL
        let fast: String, smart: String
        let dialect: Dialect

        public static let deepSeek = Server(
            base: URL(string: "https://api.deepseek.com")!, fast: "deepseek-flash", smart: "deepseek-flash", dialect: .deepSeek)
        public static let openAI = Server(
            base: URL(string: "https://api.openai.com/v1")!, fast: "gpt-6-luna", smart: "gpt-6.1-terra", dialect: .openAI)
    }

    private let server: Server
    private let isSmart: Bool
    private let events: EventStream
    private let key: @Sendable () throws -> String
    private let runner = TurnRunner()

    public init(_ server: Server, isSmart: Bool = false, key: @escaping @Sendable () throws -> String) {
        self.init(server, isSmart: isSmart, events: EventStream(), key: key)
    }

    init(_ server: Server, isSmart: Bool = false, events: EventStream, key: @escaping @Sendable () throws -> String) {
        (self.server, self.isSmart, self.events, self.key) = (server, isSmart, events, key)
    }

    public func prepare(instructions: String) async throws {
        let asked = try request("models")
        do {
            let (data, response) = try await events.session.data(for: asked)
            guard let http = response as? HTTPURLResponse else { throw BrainError.unavailable }
            if http.statusCode != 200 { throw Self.failure(http.statusCode, data, http) }
        } catch let error as URLError {
            throw EventStream.translate(error)
        }
    }

    public func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream { continuation in
            var usage: Usage?, ending: String?
            do {
                try await events.run(request("chat/completions", body(input)), failure: Self.failure) { event in
                    if let error = Self.error(in: event) { throw Self.named(error, status: 200, retryAfter: nil) }
                    if let spent = event["usage"] as? [String: Any] { usage = Self.usage(spent) }
                    if event["type"] as? String == EventStream.done { return true }
                    guard let choice = (event["choices"] as? [[String: Any]])?.first else { return false }
                    let delta = choice["delta"] as? [String: Any] ?? [:]
                    func text(_ name: String) -> String? { (delta[name] as? String).flatMap { $0.isEmpty ? nil : $0 } }
                    if text("refusal") != nil { throw BrainError.declined }
                    if text("reasoning_content") ?? text("reasoning") != nil { continuation.yield(.thinking) }
                    if let words = text("content") { continuation.yield(.text(words)) }
                    ending = choice["finish_reason"] as? String ?? ending
                    return false
                }
            } catch BrainError.interrupted where ending != nil {}
            if let usage { continuation.yield(.usage(usage)) }
            switch ending {
            case nil: throw BrainError.interrupted
            case "length": throw BrainError.cutOff
            case "content_filter": throw BrainError.declined
            case "insufficient_system_resource", "aborted": throw BrainError.unavailable
            default: break
            }
        }
    }

    public func interrupt() async { await runner.cancel() }

    func body(_ input: TurnInput) -> [String: Any] {
        var messages: [[String: Any]] = [["role": server.dialect == .openAI ? "developer" : "system", "content": input.instructions]]
        messages += input.history.map { ["role": $0.role.rawValue, "content": $0.text] }
        if let screenshot = input.screenshot {
            var picture = ["url": "data:image/jpeg;base64,\(screenshot.jpeg.base64EncodedString())"]
            if server.dialect == .openAI { picture["detail"] = "high" }
            messages.append(["role": "user", "content": [["type": "image_url", "image_url": picture], ["type": "text", "text": input.text]]])
        } else {
            messages.append(["role": "user", "content": input.text])
        }

        let isSmart = isSmart || input.isSmart, model = isSmart ? server.smart : server.fast
        let longest = isSmart ? 16_384 : 2_048
        var body: [String: Any] = ["model": model, "messages": messages, "stream": true, "stream_options": ["include_usage": true]]
        switch server.dialect {
        case .deepSeek:
            body["max_tokens"] = longest
            body["thinking"] = ["type": isSmart ? "enabled" : "disabled"]
            if isSmart { body["reasoning_effort"] = "low" }
        case .openAI:
            body["max_completion_tokens"] = longest
            body["reasoning_effort"] = isSmart ? "low" : "none"
        }
        return body
    }

    private func request(_ path: String, _ body: [String: Any]? = nil) throws -> URLRequest {
        let url = server.base.appending(path: path), headers = ["Authorization": "Bearer \(try key())"]
        if let body { return try EventStream.post(url, body, headers: headers) }
        var request = URLRequest(url: url)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }

    static func usage(_ spent: [String: Any]) -> Usage {
        let cached = (spent["prompt_tokens_details"] as? [String: Any])?["cached_tokens"] ?? spent["prompt_cache_hit_tokens"]
        return Usage(input: spent["prompt_tokens"] as? Int ?? 0, cachedInput: cached as? Int ?? 0, output: spent["completion_tokens"] as? Int ?? 0)
    }

    private static func error(in reply: [String: Any]) -> [String: Any]? {
        reply["error"] as? [String: Any] ?? (reply["error"] as? String).map { ["message": $0] }
    }

    static func failure(_ status: Int, _ body: Data, _ response: HTTPURLResponse) -> BrainError {
        let reply = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
        return named(error(in: reply) ?? [:], status: status, retryAfter: EventStream.retryAfter(response))
    }

    private static let outOfCredit: Set = [
        "insufficient_quota", "credit_balance_exhausted", "api_key_spend_limit_exceeded", "project_spend_limit_exceeded",
        "organization_spend_limit_exceeded", "organization_usage_limit_exceeded",
    ]

    private static func named(_ error: [String: Any], status: Int, retryAfter: TimeInterval?) -> BrainError {
        let names = Set([error["code"], error["type"]].compactMap { $0 as? String })
        if status == 402 || !names.isDisjoint(with: outOfCredit) { return .noCredit }
        if status == 429 || names.contains("rate_limit_exceeded") || names.contains("slow_down") { return .limitReached(retryAfter: retryAfter) }
        if status == 401 || names.contains("invalid_api_key") { return .keyRejected }
        if status >= 500 || names.contains("server_error") { return .unavailable }
        return .failed(status: status, message: error["message"] as? String ?? "")
    }
}
