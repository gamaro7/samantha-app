import Foundation
import Testing
@testable import SamanthaBrain

private typealias Server = CompatibleBrain.Server

private func brain(_ reply: FakeServer.Reply = .init(), _ server: Server = .deepSeek, isSmart: Bool = false) -> CompatibleBrain {
    CompatibleBrain(server, isSmart: isSmart, events: EventStream(session: FakeServer.session(reply)), key: { "test" })
}

private func collect(_ brain: some Brain) async -> (events: [BrainEvent], error: BrainError?) {
    var events: [BrainEvent] = []
    do {
        for try await event in brain.turn(TurnInput(instructions: "i", text: "t")) { events.append(event) }
        return (events, nil)
    } catch { return (events, error as? BrainError) }
}

private func chunk(_ delta: String, _ ending: String = "null", usage: String = "null") -> String {
    "data: {\"object\":\"chat.completion.chunk\",\"choices\":[{\"index\":0,\"delta\":{\(delta)},\"finish_reason\":\(ending)}],\"usage\":\(usage)}\n\n"
}
private func word(_ text: String) -> String { chunk("\"content\":\"\(text)\"") }
private let done = "data: [DONE]\n\n"

@Suite struct CompatibleTests {
    @Test func deepSeekSaysWhatItCostWithTheLastWord() async {
        let spent = #"{"prompt_tokens":900,"completion_tokens":7,"prompt_cache_hit_tokens":832,"prompt_tokens_details":{"cached_tokens":832}}"#
        let thought = chunk(#""content":null,"reasoning_content":"hm""#)
        let result = await collect(brain(.init(chunks: [thought, word("press"), word(" #1\\n"), chunk(#""content":"""#, #""stop""#, usage: spent), done])))
        #expect(result.error == nil)
        #expect(result.events == [.thinking, .text("press"), .text(" #1\n"), .usage(Usage(input: 900, cachedInput: 832, output: 7))])
    }

    @Test func openAISaysItInAChunkOfItsOwn() async {
        let spent = #"data: {"choices":[],"usage":{"prompt_tokens":50,"completion_tokens":3,"prompt_tokens_details":{"cached_tokens":0}}}"# + "\n\n"
        let result = await collect(brain(.init(chunks: [word("hi"), chunk("", #""stop""#), spent, done])))
        #expect(result.error == nil)
        #expect(result.events == [.text("hi"), .usage(Usage(input: 50, output: 3))])
    }

    @Test func aServerMayLeaveOutTheUsageAndTheEndMark() async {
        let ollama = chunk(#""content":"","reasoning":"hm""#)
        let result = await collect(brain(.init(chunks: [ollama, word("hi"), chunk("", #""stop""#)])))
        #expect(result.error == nil)
        #expect(result.events == [.thinking, .text("hi")])
    }

    @Test func aReplyThatDidNotEndNormallyThrows() async {
        func error(_ chunks: String...) async -> BrainError? { await collect(brain(.init(chunks: chunks))).error }
        #expect(await error(word("press")) == .interrupted)
        #expect(await error(word("press"), done) == .interrupted)
        #expect(await error(word("press"), chunk("", #""length""#), done) == .cutOff)
        #expect(await error(word("press"), chunk("", #""content_filter""#), done) == .declined)
        #expect(await error(word("press"), chunk("", #""insufficient_system_resource""#), done) == .unavailable)
        #expect(await error(chunk(#""refusal":"I can't help with that""#)) == .declined)
        #expect(await error("data: {\"error\":{\"message\":\"model crashed\"}}\n\n") == .failed(status: 200, message: "model crashed"))
    }

    @Test func refusedRequestsAreNamed() async {
        func error(_ status: Int, _ code: String = "x") async -> BrainError? {
            await collect(brain(.init(status: status, headers: ["retry-after": "12"], chunks: [#"{"error":{"code":"\#(code)","message":"bad"}}"#]))).error
        }
        #expect(await error(401) == .signedOut)
        #expect(await error(402) == .noCredit)
        #expect(await error(429) == .limitReached(retryAfter: 12))
        #expect(await error(429, "insufficient_quota") == .noCredit)
        #expect(await error(503) == .unavailable)
        #expect(await error(404) == .failed(status: 404, message: "bad"))
        let plain = FakeServer.Reply(status: 400, chunks: [#"{"error":"no such model"}"#])
        #expect(await collect(brain(plain)).error == .failed(status: 400, message: "no such model"))
    }

    @Test func eachServerGetsItsOwnWords() throws {
        func body(_ server: Server, isSmart: Bool = false, retry: Bool = false) -> [String: Any] {
            brain(.init(), server, isSmart: isSmart).body(TurnInput(instructions: "fixed", text: "now", isSmart: retry))
        }
        func thinking(_ body: [String: Any]) -> String? { (body["thinking"] as? [String: String])?["type"] }
        let openAI = try Server(address: "https://api.openai.com/v1", model: "gpt-6-luna", smartModel: "gpt-6.1-terra")
        let ollama = try Server(address: "localhost:11434", model: "qwen")

        #expect(thinking(body(.deepSeek)) == "disabled" && thinking(body(.deepSeek, retry: true)) == "enabled")
        #expect(body(.deepSeek, isSmart: true)["model"] as? String == "deepseek-flash")
        #expect(body(.deepSeek)["max_tokens"] != nil && body(.deepSeek)["max_completion_tokens"] == nil)

        #expect(body(openAI)["reasoning_effort"] as? String == "none" && body(openAI, retry: true)["reasoning_effort"] as? String == "low")
        #expect(body(openAI, isSmart: true)["model"] as? String == "gpt-6.1-terra")
        #expect(body(openAI)["max_tokens"] == nil && thinking(body(openAI)) == nil)

        #expect(body(ollama, isSmart: true)["model"] as? String == "qwen")
        #expect(body(ollama)["reasoning_effort"] == nil && thinking(body(ollama)) == nil)
    }

    @Test func theInstructionsComeFirstAndThePictureLast() throws {
        let input = TurnInput(
            instructions: "fixed", history: [.init(.user, "a"), .init(.assistant, "b")], text: "now", screenshot: .init(jpeg: Data([1, 2, 3])))
        let messages = try #require(brain().body(input)["messages"] as? [[String: Any]])
        #expect(messages.map { $0["role"] as? String } == ["system", "user", "assistant", "user"])
        let content = try #require(messages.last?["content"] as? [[String: Any]])
        #expect(content.map { $0["type"] as? String } == ["image_url", "text"])
        #expect((content[0]["image_url"] as? [String: String])?["url"] == "data:image/jpeg;base64,AQID")
    }

    @Test func addressesAreCompletedAndMustBeEncrypted() throws {
        for (typed, url) in [
            ("https://api.openai.com/v1", "https://api.openai.com/v1"), ("https://api.openai.com/v1/", "https://api.openai.com/v1"),
            ("api.openai.com", "https://api.openai.com/v1"), (" localhost:11434 ", "http://localhost:11434/v1"),
            ("http://127.0.0.1:1234/v1/chat/completions", "http://127.0.0.1:1234/v1"), ("http://[::1]:8080", "http://[::1]:8080/v1"),
            ("studio.local:11434", "http://studio.local:11434/v1"), ("192.168.1.20:11434", "http://192.168.1.20:11434/v1"),
            ("https://openrouter.ai/api/v1", "https://openrouter.ai/api/v1"),
        ] { #expect(try Server.url(typed).absoluteString == url) }
        for address in ["http://example.com/v1", "http://8.8.8.8", "http://10.example.com", "http://172.32.0.1", "http://[2001:db8::1]"] {
            #expect(throws: Server.AddressProblem.notEncrypted) { try Server.url(address) }
        }
        for address in ["", "ftp://localhost", "https://", "https://name:secret@example.com", "https://example.com/v1?key=1", "file:///etc"] {
            #expect(throws: Server.AddressProblem.unreadable, "\(address)") { try Server.url(address) }
        }
    }

    @Test func aKeyBelongsToOneServer() {
        var connection = Connection(.other)
        let openAI = connection.keyAccount
        #expect(connection.needsKey)
        connection.address = "api.openai.com/v1/"
        #expect(connection.keyAccount == openAI)
        connection.address = "https://example.com/v1"
        #expect(connection.keyAccount != openAI && connection.keyAccount != nil && !connection.needsKey)
        connection.address = "http://example.com"
        #expect(connection.keyAccount == nil)
    }

    @Test func withoutAKeyNothingIsSent() async throws {
        let keychain = Keychain(service: "app.samantha.tests.\(UUID().uuidString)")
        for provider in Connection.Provider.allCases {
            #expect(await collect(CurrentBrain(try Connection(provider).brain(keychain: keychain))).error == .notConnected)
        }
    }

    @Test func settingsAreKeptWithoutTheKey() throws {
        var connection = Connection(.other)
        (connection.address, connection.model, connection.isSmart) = ("localhost:11434", "qwen", true)
        let saved = try JSONEncoder().encode(connection)
        #expect(try JSONDecoder().decode(Connection.self, from: saved) == connection)
    }

    @Test func thePlansModelsArePickedBySize() {
        func pick(_ ids: [String], _ isSmart: Bool) -> String? { ChatGPTBrain.pick(from: ids.map { .init(id: $0, name: $0) }, isSmart: isSmart)?.id }
        let all = ["gpt-6.3-astra", "gpt-6.2-sol", "gpt-6.1-terra", "gpt-6-luna"]
        #expect(pick(all, false) == "gpt-6-luna" && pick(all, true) == "gpt-6.1-terra")
        #expect(pick(["something-new"], false) == "something-new" && pick([], true) == nil)
    }
}
