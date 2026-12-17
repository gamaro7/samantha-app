import Foundation
import Network

/// DeepSeek, OpenAI, and any server that speaks OpenAI's chat completions, such as Ollama.
public struct CompatibleBrain: Brain {
    public struct Server: Equatable, Sendable {
        /// The names for "don't think" and "at most this long" differ.
        enum Dialect: Sendable { case deepSeek, openAI, plain }

        let base: URL
        let fast: String, smart: String
        let dialect: Dialect

        /// The same model thinks for Smart, because the stronger one can't see screenshots.
        public static let deepSeek = Server(
            base: URL(string: "https://api.deepseek.com")!, fast: "deepseek-flash", smart: "deepseek-flash", dialect: .deepSeek)
    }

    private let server: Server
    private let isSmart: Bool
    private let events: EventStream
    private let key: @Sendable () throws -> String?
    private let runner = TurnRunner()

    /// `key` returns nil for a server that needs none.
    public init(_ server: Server, isSmart: Bool = false, key: @escaping @Sendable () throws -> String?) {
        self.init(server, isSmart: isSmart, events: EventStream(), key: key)
    }

    init(_ server: Server, isSmart: Bool = false, events: EventStream, key: @escaping @Sendable () throws -> String?) {
        (self.server, self.isSmart, self.events, self.key) = (server, isSmart, events, key)
    }

    public func prepare(instructions: String) async throws {
        // DeepSeek and OpenAI cache by themselves, so opening the connection is enough. A server of the user's own may
        // have to load the model first, and one request makes it do that.
        var asked = try request("models")
        if server.dialect == .plain {
            var body = self.body(TurnInput(instructions: instructions, text: "Ready?"))
            (body["max_tokens"], body["stream"], body["stream_options"]) = (1, nil, nil)
            asked = try request("chat/completions", body)
        }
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
            } catch BrainError.interrupted where ending != nil {}  // Some servers just close after the last word.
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

    // MARK: - Request

    func body(_ input: TurnInput) -> [String: Any] {
        var messages: [[String: Any]] = [["role": "system", "content": input.instructions]]
        messages += input.history.map { ["role": $0.role.rawValue, "content": $0.text] }
        if let screenshot = input.screenshot {
            let picture = ["url": "data:image/jpeg;base64,\(screenshot.jpeg.base64EncodedString())"]
            messages.append(["role": "user", "content": [["type": "image_url", "image_url": picture], ["type": "text", "text": input.text]]])
        } else {
            messages.append(["role": "user", "content": input.text])
        }

        let isSmart = isSmart || input.isSmart, model = isSmart ? server.smart : server.fast
        // What it thinks counts too.
        let longest = isSmart ? 8_192 : 2_048
        var body: [String: Any] = ["model": model, "messages": messages, "stream": true, "stream_options": ["include_usage": true]]
        switch server.dialect {
        case .deepSeek:
            body["max_tokens"] = longest
            body["thinking"] = ["type": isSmart ? "enabled" : "disabled"]
            if isSmart { body["reasoning_effort"] = "low" }
        case .openAI:
            body["max_completion_tokens"] = longest
            // Other models may refuse either word.
            if Connection.openAIModels.contains(model) { body["reasoning_effort"] = isSmart ? "low" : "none" }
        case .plain: body["max_tokens"] = longest
        }
        return body
    }

    private func request(_ path: String, _ body: [String: Any]? = nil) throws -> URLRequest {
        let url = server.base.appending(path: path), headers = try key().map { ["Authorization": "Bearer \($0)"] } ?? [:]
        if let body { return try EventStream.post(url, body, headers: headers) }
        var request = URLRequest(url: url)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }

    // MARK: - Answer

    static func usage(_ spent: [String: Any]) -> Usage {
        let cached = (spent["prompt_tokens_details"] as? [String: Any])?["cached_tokens"] ?? spent["prompt_cache_hit_tokens"]
        return Usage(input: spent["prompt_tokens"] as? Int ?? 0, cachedInput: cached as? Int ?? 0, output: spent["completion_tokens"] as? Int ?? 0)
    }

    /// Some servers send only a sentence.
    private static func error(in reply: [String: Any]) -> [String: Any]? {
        reply["error"] as? [String: Any] ?? (reply["error"] as? String).map { ["message": $0] }
    }

    static func failure(_ status: Int, _ body: Data, _ response: HTTPURLResponse) -> BrainError {
        let reply = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
        return named(error(in: reply) ?? [:], status: status, retryAfter: EventStream.retryAfter(response))
    }

    private static func named(_ error: [String: Any], status: Int, retryAfter: TimeInterval?) -> BrainError {
        switch (status, error["code"] as? String) {
        case (_, "insufficient_quota"), (402, _): .noCredit
        case (_, "rate_limit_exceeded"), (429, _): .limitReached(retryAfter: retryAfter)
        case (_, "invalid_api_key"), (401, _), (403, _): .signedOut
        case (_, "server_error"), (500..., _): .unavailable
        default: .failed(status: status, message: error["message"] as? String ?? "")
        }
    }
}

extension CompatibleBrain.Server {
    public enum AddressProblem: Error, Equatable, Sendable { case unreadable, notEncrypted }

    /// OpenAI, or a server of the user's own. `address` may be as short as "localhost:11434".
    public init(address: String, model: String, smartModel: String = "") throws(AddressProblem) {
        let url = try Self.url(address)
        self.init(base: url, fast: model, smart: smartModel.isEmpty ? model : smartModel, dialect: url.host() == "api.openai.com" ? .openAI : .plain)
    }

    /// What is on screen goes there, so it has to be encrypted unless it stays on this Mac or the local network.
    static func url(_ address: String) throws(AddressProblem) -> URL {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "http://" + text }
        let hasScheme = address.contains("://")
        guard var parts = URLComponents(string: text), let host = parts.host, !host.isEmpty, let scheme = parts.scheme?.lowercased(),
            ["http", "https"].contains(scheme), parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil
        else { throw .unreadable }
        let isLocal = isLocal(host)
        if !hasScheme, !isLocal { parts.scheme = "https" }
        guard parts.scheme?.lowercased() == "https" || isLocal else { throw .notEncrypted }
        for end in ["/", "/chat/completions", "/"] where parts.path.hasSuffix(end) { parts.path.removeLast(end.count) }
        if parts.path.isEmpty { parts.path = "/v1" }
        guard let url = parts.url else { throw .unreadable }
        return url
    }

    /// On this Mac or the local network.
    static func isLocal(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if let address = IPv4Address(host) {
            let bytes = [UInt8](address.rawValue)
            return switch (bytes[0], bytes[1]) {
            case (127, _), (10, _), (192, 168), (169, 254), (172, 16...31): true
            default: false
            }
        }
        if let address = IPv6Address(host) {
            let bytes = [UInt8](address.rawValue)
            return address.isLoopback || bytes[0] & 0xfe == 0xfc || bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80
        }
        return host.hasSuffix(".local") || host.hasSuffix(".localhost") || !host.contains(".") && host.first?.isLetter == true
    }
}
