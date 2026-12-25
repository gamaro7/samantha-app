import Foundation

struct CompatibleBrain: Brain {
    struct Server: Equatable, Sendable {
        enum Dialect: Sendable { case deepSeek, openAI, local }

        let base: URL
        let fast: String, smart: String
        let dialect: Dialect
        var context: Int?

        static let deepSeek = Server(
            base: URL(string: "https://api.deepseek.com")!, fast: "deepseek-flash", smart: "deepseek-flash", dialect: .deepSeek)
        static let openAI = Server(
            base: URL(string: "https://api.openai.com/v1")!, fast: "gpt-6-luna", smart: "gpt-6.1-terra", dialect: .openAI)
        static func local(_ model: LocalModel) -> Server {
            Server(base: model.server, fast: model.name, smart: model.name, dialect: .local, context: model.context ?? LocalModel.leastContext)
        }
    }

    private let server: Server
    private let isSmart: Bool
    private let events: EventStream
    private let key: String?
    private let temperature: Double?
    private let runner = TurnRunner()

    init(_ server: Server, isSmart: Bool = false, key: String?, temperature: Double? = nil) {
        self.init(server, isSmart: isSmart, events: EventStream(silence: server.dialect == .local ? 300 : 60), key: key, temperature: temperature)
    }

    init(_ server: Server, isSmart: Bool = false, events: EventStream, key: String?, temperature: Double? = nil) {
        (self.server, self.isSmart, self.events, self.key, self.temperature) = (server, isSmart, events, key, temperature)
    }

    var firstWordWait: Duration? { server.dialect == .local ? .seconds(120) : nil }

    func prepare(instructions: String, tools: Toolset?) async throws {
        guard server.dialect == .local else {
            try await events.check(request("models"), failure: Self.failure)
            return
        }
        var warming = body(TurnInput(instructions: instructions, text: "Ready?", tools: tools))
        (warming["max_tokens"], warming["stream"], warming["stream_options"]) = (1, false, nil)
        try await events.check(request("chat/completions", warming), failure: Self.failure)
    }

    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        runner.stream(isAside: input.isAside) { continuation in
            var usage: Usage?, ending: String?, calls: [Int: Tools.Call] = [:], current: Int?, reply = Tools.Reply(usesTools: input.tools != nil)
            func endCall() {
                if let current, let call = calls[current] { continuation.yield(reply.act(call)) }
                current = nil
            }
            defer { continuation.yield(reply.pause()) }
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
                    if let words = text("content") {
                        endCall()
                        continuation.yield(reply.speak(words))
                    }
                    for piece in delta["tool_calls"] as? [[String: Any]] ?? [] {
                        continuation.yield(reply.pause())
                        let index = piece["index"] as? Int ?? 0
                        if current != index { endCall() }
                        current = index
                        var call = calls[index] ?? Tools.Call()
                        let function = piece["function"] as? [String: Any] ?? [:]
                        call.name += function["name"] as? String ?? ""
                        call.arguments += function["arguments"] as? String ?? ""
                        calls[index] = call
                    }
                    ending = choice["finish_reason"] as? String ?? ending
                    return false
                }
            } catch BrainError.interrupted where ending != nil {}
            if ending != nil { endCall() }
            continuation.yield(reply.pause())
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

    func interrupt() async { await runner.cancel() }

    func body(_ asked: TurnInput) -> [String: Any] {
        let isSmart = (isSmart || asked.isSmart) && !asked.isAside, temperature = asked.isAside ? 0 : temperature ?? (asked.isSeeing ? 0 : nil), model = isSmart ? server.smart : server.fast
        let (input, longest) = server.context.map { asked.fitting(into: $0, replying: isSmart ? 16_384 : 2_048, atLeast: isSmart ? 8_192 : 2_048) }
            ?? (asked, isSmart ? 16_384 : 2_048)
        var messages: [[String: Any]] = [["role": server.dialect == .openAI ? "developer" : "system", "content": input.instructions]]
        for turn in Tools.turns(input) {
            switch turn {
            case .assistant(let spoken, let uses):
                var reply: [String: Any] = ["role": "assistant", "content": spoken.isEmpty ? NSNull() : spoken as Any]
                if !uses.isEmpty {
                    reply["tool_calls"] = uses.map { ["id": $0.id, "type": "function", "function": ["name": $0.name, "arguments": Tools.json($0.input)]] }
                }
                messages.append(reply)
            case .user(let text, let answers, let screenshot):
                messages += answers.map { ["role": "tool", "tool_call_id": $0.id, "content": $0.result] }
                guard let screenshot else {
                    messages.append(["role": "user", "content": text])
                    continue
                }
                var picture = ["url": "data:image/jpeg;base64,\(screenshot.jpeg.base64EncodedString())"]
                if server.dialect == .deepSeek { picture["detail"] = "high" }
                messages.append(["role": "user", "content": [["type": "image_url", "image_url": picture], ["type": "text", "text": text]]])
            }
        }

        var body: [String: Any] = ["model": model, "messages": messages, "stream": true, "stream_options": ["include_usage": true]]
        if let tools = input.tools { body["tools"] = Tools.openAI(tools) }
        switch server.dialect {
        case .deepSeek:
            body["max_tokens"] = longest
            body["thinking"] = ["type": isSmart ? "enabled" : "disabled"]
            if isSmart { body["reasoning_effort"] = "low" } else if let temperature { body["temperature"] = temperature }
        case .openAI:
            body["max_completion_tokens"] = longest
            body["reasoning_effort"] = isSmart ? "low" : "none"
        case .local:
            body["max_tokens"] = longest
            body["reasoning_effort"] = isSmart ? "low" : "none"
            if let temperature { body["temperature"] = temperature }
        }
        return body
    }

    private func request(_ path: String, _ body: [String: Any]? = nil) throws -> URLRequest {
        guard key != nil || server.dialect == .local else { throw BrainError.notConnected }
        let url = server.base.appending(path: path), headers = key.map { ["Authorization": "Bearer \($0)"] } ?? [:]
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
        let meant = status == 402 || !names.isDisjoint(with: outOfCredit) ? 402
            : status == 429 || names.contains("rate_limit_exceeded") || names.contains("slow_down") ? 429
            : status == 401 || names.contains("invalid_api_key") ? 401
            : names.contains("server_error") ? 500 : status
        return .http(meant, message: error["message"] as? String ?? "", retryAfter: retryAfter)
    }
}

extension TurnInput {
    private static let picture = 2_000

    var now: Message { Message(.user, text, screenshot: screenshot) }

    func fitting(into context: Int, replying longest: Int, atLeast least: Int) -> (TurnInput, Int) {
        func cost(_ text: String) -> Int { Self.tokens(in: text) + 12 }
        let tools = tools.flatMap { try? JSONSerialization.data(withJSONObject: Tools.openAI($0)) }.map { Self.tokens(in: String(decoding: $0, as: UTF8.self)) } ?? 0
        let fixed = cost(instructions) + tools + (screenshot == nil ? 0 : Self.picture), room = context - least
        var fitted = self, used = fixed + cost(text) + history.reduce(0) { $0 + cost($1.text) + ($1.screenshot == nil ? 0 : Self.picture) }
        for (index, message) in history.enumerated() where used > room && message.screenshot != nil {
            fitted.history[index].screenshot = nil
            used -= Self.picture
        }
        while used > room, fitted.history.count >= 2 {
            used -= cost(fitted.history[0].text) + cost(fitted.history[1].text)
            fitted.history.removeFirst(2)
        }
        if used > room {
            fitted.text = Self.cut(text, toTokens: room - fixed - 12 - fitted.history.reduce(0) { $0 + cost($1.text) })
            used = fixed + cost(fitted.text) + fitted.history.reduce(0) { $0 + cost($1.text) }
        }
        return (fitted, min(longest, context - used))
    }

    static func tokens(in text: String) -> Int {
        let scalars = Array(text.unicodeScalars), joinsTheNext = Set("|\"'(-#[{<".unicodeScalars)
        var count = 0, letters = 0
        for (index, scalar) in scalars.enumerated() {
            if scalar.isASCIILetter {
                letters += 1
                continue
            }
            count += (letters + 3) / 4
            letters = 0
            if scalar == " " {
                let next = index + 1 < scalars.count ? scalars[index + 1] : nil
                count += next.map { $0.isASCIILetter || joinsTheNext.contains($0) } == true ? 0 : 1
            } else {
                count += scalar.value > 0xFFFF ? 2 : 1
            }
        }
        return (count + (letters + 3) / 4) * 11 / 10
    }

    static func cut(_ text: String, toTokens budget: Int) -> String {
        var kept = text.count, cut = text
        while kept > 0, case let size = tokens(in: cut), size > budget {
            kept = min(kept - 1, kept * max(budget, 0) / size)
            cut = text.prefix(kept / 2) + "\n…\n" + text.suffix(kept / 2)
        }
        return cut
    }
}

private extension Unicode.Scalar {
    var isASCIILetter: Bool { ("a"..."z").contains(self) || ("A"..."Z").contains(self) }
}
