import Foundation
import Testing
@testable import SamanthaBrain

final class FakeServer: URLProtocol, @unchecked Sendable {
    struct Reply { var status = 200; var headers: [String: String] = [:]; var chunks: [String] = [] }
    nonisolated(unsafe) private static var replies: [String: Reply] = [:]
    private static let lock = NSLock()

    static func session(_ reply: Reply) -> URLSession {
        let id = UUID().uuidString
        lock.withLock { replies[id] = reply }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeServer.self]
        configuration.httpAdditionalHeaders = ["x-test": id]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let id = request.value(forHTTPHeaderField: "x-test") ?? ""
        guard let reply = Self.lock.withLock({ Self.replies[id] }), let url = request.url else { return }
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for chunk in reply.chunks { client?.urlProtocol(self, didLoad: Data(chunk.utf8)) }
        client?.urlProtocolDidFinishLoading(self)
    }
}

private func brain(_ reply: FakeServer.Reply, model: ClaudeBrain.Model = .haiku, _ thinking: ClaudeBrain.Thinking = .off) -> ClaudeBrain {
    ClaudeBrain(model: model, thinking: thinking, events: EventStream(session: FakeServer.session(reply)), key: { "test" })
}

private func collect(_ brain: ClaudeBrain) async -> (events: [BrainEvent], error: BrainError?) {
    var events: [BrainEvent] = []
    do {
        for try await event in brain.turn(TurnInput(instructions: "i", text: "t")) { events.append(event) }
        return (events, nil)
    } catch { return (events, error as? BrainError) }
}

private func event(_ json: String) -> String { "event: x\ndata: \(json)\n\n" }
private let start = event(#"{"type":"message_start","message":{"usage":{"input_tokens":5,"cache_read_input_tokens":900,"cache_creation_input_tokens":10}}}"#)
private func text(_ text: String) -> String {
    event(#"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"\#(text)"}}"#)
}
private func stop(_ reason: String) -> String {
    event(#"{"type":"message_delta","delta":{"stop_reason":"\#(reason)"},"usage":{"output_tokens":7}}"#)
}
private let end = event(#"{"type":"message_stop"}"#)

@Suite struct ClaudeBrainTests {
    @Test func textArrivesInOrderAndThinkingIsSkipped() async {
        let thinking = event(#"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"hm"}}"#)
        let result = await collect(brain(.init(chunks: [start, thinking, text("press"), text(" #1\\n"), stop("end_turn"), end])))
        #expect(result.error == nil)
        #expect(result.events == [.text("press"), .text(" #1\n"), .usage(Usage(input: 915, cachedInput: 900, output: 7))])
    }

    @Test func aReplyThatDidNotEndNormallyThrows() async {
        #expect(await collect(brain(.init(chunks: [start, text("press"), stop("refusal"), end]))).error == .declined)
        #expect(await collect(brain(.init(chunks: [start, text("press"), stop("max_tokens"), end]))).error == .cutOff)
        #expect(await collect(brain(.init(chunks: [start, text("press")]))).error == .interrupted)
        let overloaded = event(#"{"type":"error","error":{"type":"overloaded_error","message":"busy"}}"#)
        #expect(await collect(brain(.init(chunks: [start, overloaded]))).error == .unavailable)
    }

    @Test func refusedRequestsAreNamed() async {
        let body = [#"{"type":"error","error":{"type":"x","message":"bad field"}}"#]
        #expect(await collect(brain(.init(status: 401, chunks: body))).error == .keyRejected)
        #expect(await collect(brain(.init(status: 429, headers: ["retry-after": "12"], chunks: body))).error == .limitReached(retryAfter: 12))
        #expect(await collect(brain(.init(status: 529, chunks: body))).error == .unavailable)
        #expect(await collect(brain(.init(status: 400, chunks: body))).error == .failed(status: 400, message: "bad field"))
    }

    @Test func requestsFollowTheModelRules() throws {
        let input = TurnInput(
            instructions: "fixed", history: [.init(.user, "a"), .init(.assistant, "b")], text: "now",
            screenshot: .init(jpeg: Data([1, 2, 3])))
        func body(_ model: ClaudeBrain.Model, _ thinking: ClaudeBrain.Thinking) -> [String: Any] {
            brain(.init(), model: model, thinking).body(input)
        }
        func thinking(_ body: [String: Any]) -> String? { (body["thinking"] as? [String: String])?["type"] }
        #expect(thinking(body(.haiku, .off)) == "disabled")
        #expect(thinking(body(.sonnet, .off)) == "between_tools")
        #expect(thinking(body(.opus, .off)) == nil)
        #expect(thinking(body(.haiku, .lowEffort)) == nil)
        #expect(body(.sonnet, .off)["fallbacks"] as? String == "default" && body(.opus, .off)["fallbacks"] as? String == "default")

        let haiku = body(.haiku, .off)
        for field in ["temperature", "top_p", "top_k", "fallbacks"] { #expect(haiku[field] == nil) }
        let system = try #require(haiku["system"] as? [[String: Any]])
        #expect(system.first?["text"] as? String == "fixed")
        #expect(system.first?["cache_control"] != nil)
        let messages = try #require(haiku["messages"] as? [[String: Any]])
        #expect(messages.map { $0["role"] as? String } == ["user", "assistant", "user"])
        let content = try #require(messages.last?["content"] as? [[String: Any]])
        #expect(content.map { $0["type"] as? String } == ["image", "text"])
    }
}
