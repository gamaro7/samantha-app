import Foundation

/// The user's ChatGPT plan, through OpenAI's own sign-in.
public struct ChatGPTBrain: Brain {
    public struct Model: Equatable, Sendable {
        public let id: String
        public let name: String
    }

    private static let base = URL(string: "https://api.openai.com/v1")!

    /// What the plan offers, asked for once.
    private actor Offer {
        private var models: [Model] = []
        func models(_ account: ChatGPTAccount) async throws -> [Model] {
            if models.isEmpty { models = try await ChatGPTBrain.models(for: account) }
            return models
        }
    }

    private let account: ChatGPTAccount
    private let model: String?
    private let isSmart: Bool
    private let offer = Offer()
    private let events = EventStream()
    private let runner = TurnRunner()

    /// Without a model it picks one that suits Fast or Smart.
    public init(account: ChatGPTAccount, model: String? = nil, isSmart: Bool = false) {
        (self.account, self.model, self.isSmart) = (account, model, isSmart)
    }

    /// The list says nothing about speed, so this goes by OpenAI's names for its sizes.
    public static func pick(from models: [Model], isSmart: Bool) -> Model? {
        let sizes = isSmart ? ["terra", "sol", "astra"] : ["luna", "mini", "terra"]
        return sizes.lazy.compactMap { size in models.first { $0.id.contains(size) } }.first ?? models.first
    }

    private func model(for input: TurnInput) async throws -> String {
        if let model { return model }
        let models = try await offer.models(account)
        guard let model = Self.pick(from: models, isSmart: isSmart || input.isSmart) else { throw BrainError.notEligible }
        return model.id
    }

    public static func models(for account: ChatGPTAccount) async throws -> [Model] {
        var request = URLRequest(url: base.appending(path: "models"))
        request.setValue("Bearer \(try await account.accessToken())", forHTTPHeaderField: "Authorization")
        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: request) } catch let error as URLError { throw EventStream.translate(error) }
        guard let http = response as? HTTPURLResponse else { throw BrainError.unavailable }
        guard http.statusCode == 200 else { throw failure(http.statusCode, data, http) }
        let reply = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (reply?["models"] as? [[String: Any]] ?? []).compactMap { entry in
            guard entry["visibility"] as? String == "list", let id = entry["slug"] as? String else { return nil }
            return Model(id: id, name: entry["display_name"] as? String ?? id)
        }
    }

    public func prepare(instructions: String) async throws {
        // Opens the connection and refreshes the token if needed, without using the plan.
        var request = URLRequest(url: Self.base.appending(path: "models"))
        request.setValue("Bearer \(try await account.accessToken())", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await events.session.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw Self.failure(http.statusCode, data, http)
            }
        } catch let error as URLError {
            throw EventStream.translate(error)
        }
    }

    public func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream { continuation in
            let token = try await account.accessToken()
            let request = try EventStream.post(
                Self.base.appending(path: "responses"), Self.body(input, model: try await model(for: input)),
                headers: ["Authorization": "Bearer \(token)"])
            try await events.run(request, failure: Self.failure) { event in
                let response = event["response"] as? [String: Any] ?? [:]
                switch event["type"] as? String {
                case "response.output_item.added":
                    if (event["item"] as? [String: Any])?["type"] as? String == "reasoning" { continuation.yield(.thinking) }
                case "response.output_text.delta":
                    if let text = event["delta"] as? String { continuation.yield(.text(text)) }
                case "response.refusal.delta":
                    throw BrainError.declined
                case "response.completed":
                    let usage = response["usage"] as? [String: Any] ?? [:]
                    let cached = (usage["input_tokens_details"] as? [String: Any])?["cached_tokens"] as? Int
                    continuation.yield(.usage(Usage(
                        input: usage["input_tokens"] as? Int ?? 0, cachedInput: cached ?? 0,
                        output: usage["output_tokens"] as? Int ?? 0)))
                    return true
                case "response.incomplete":
                    let reason = (response["incomplete_details"] as? [String: Any])?["reason"] as? String
                    throw reason == "content_filter" ? BrainError.declined : .cutOff
                case "response.failed":
                    throw Self.named(response["error"] as? [String: Any] ?? [:], status: 200, retryAfter: nil)
                case "error":
                    throw Self.named(event["error"] as? [String: Any] ?? event, status: 200, retryAfter: nil)
                default: break
                }
                return false
            }
        }
    }

    public func interrupt() async { await runner.cancel() }

    static func body(_ input: TurnInput, model: String) -> [String: Any] {
        var messages: [[String: Any]] = input.history.map { message in
            let type = message.role == .user ? "input_text" : "output_text"
            return ["role": message.role.rawValue, "content": [["type": type, "text": message.text]]]
        }
        var content: [[String: Any]] = [["type": "input_text", "text": input.text]]
        if let screenshot = input.screenshot {
            let url = "data:image/jpeg;base64,\(screenshot.jpeg.base64EncodedString())"
            content.append(["type": "input_image", "image_url": url])
        }
        messages.append(["role": "user", "content": content])
        return ["model": model, "instructions": input.instructions, "input": messages, "store": false, "stream": true]
    }

    static func failure(_ status: Int, _ body: Data, _ response: HTTPURLResponse) -> BrainError {
        let reply = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
        return named(
            reply["error"] as? [String: Any] ?? ["message": reply["detail"] ?? ""], status: status,
            retryAfter: EventStream.retryAfter(response))
    }

    private static func named(_ error: [String: Any], status: Int, retryAfter: TimeInterval?) -> BrainError {
        let message = error["message"] as? String ?? ""
        switch error["code"] as? String {
        // OpenAI says not to guess from this when the plan can be used again.
        case "subscription_sharing_usage_limit_exceeded": return .limitReached(retryAfter: nil)
        case "rate_limit_exceeded": return .limitReached(retryAfter: retryAfter)
        case "subscription_sharing_user_not_eligible": return .notEligible
        case "subscription_sharing_usage_unavailable", "subscription_sharing_user_unavailable", "server_error":
            return .unavailable
        default: break
        }
        switch status {
        case 401: return .signedOut
        case 402: return .noCredit
        case 429: return .limitReached(retryAfter: retryAfter)
        case 500...: return .unavailable
        default: return .failed(status: status, message: message)
        }
    }
}
