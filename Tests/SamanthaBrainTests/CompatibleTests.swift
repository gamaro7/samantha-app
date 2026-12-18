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

    @Test func aReplyMayLeaveOutTheUsageAndTheEndMark() async {
        let result = await collect(brain(.init(chunks: [word("hi"), chunk("", #""stop""#)])))
        #expect(result.error == nil)
        #expect(result.events == [.text("hi")])
    }

    @Test func aReplyThatDidNotEndNormallyThrows() async {
        func error(_ chunks: String...) async -> BrainError? { await collect(brain(.init(chunks: chunks))).error }
        #expect(await error(word("press")) == .interrupted)
        #expect(await error(word("press"), done) == .interrupted)
        #expect(await error(word("press"), chunk("", #""length""#), done) == .cutOff)
        #expect(await error(word("press"), chunk("", #""content_filter""#), done) == .declined)
        #expect(await error(word("press"), chunk("", #""insufficient_system_resource""#), done) == .unavailable)
        #expect(await error(word("press"), chunk("", #""aborted""#), done) == .unavailable)
        #expect(await error(chunk(#""refusal":"I can't help with that""#)) == .declined)
        #expect(await error("data: {\"error\":{\"message\":\"model crashed\"}}\n\n") == .failed(status: 200, message: "model crashed"))
    }

    @Test func refusedRequestsAreNamed() async {
        func error(_ status: Int, _ code: String = "x") async -> BrainError? {
            await collect(brain(.init(status: status, headers: ["retry-after": "12"], chunks: [#"{"error":{"code":"\#(code)","message":"bad"}}"#]))).error
        }
        #expect(await error(401) == .keyRejected)
        #expect(await error(402) == .noCredit)
        #expect(await error(429) == .limitReached(retryAfter: 12))
        #expect(await error(429, "insufficient_quota") == .noCredit)
        #expect(await error(429, "project_spend_limit_exceeded") == .noCredit)
        #expect(await error(403) == .failed(status: 403, message: "bad"))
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

        #expect(thinking(body(.deepSeek)) == "disabled" && thinking(body(.deepSeek, retry: true)) == "enabled")
        #expect(body(.deepSeek, isSmart: true)["model"] as? String == Server.deepSeek.smart)
        #expect(body(.deepSeek)["max_tokens"] != nil && body(.deepSeek)["max_completion_tokens"] == nil)

        #expect(body(.openAI)["reasoning_effort"] as? String == "none" && body(.openAI, retry: true)["reasoning_effort"] as? String == "low")
        #expect(body(.openAI, isSmart: true)["model"] as? String == Server.openAI.smart)
        #expect(body(.openAI)["max_tokens"] == nil && thinking(body(.openAI)) == nil)
        func firstRole(_ server: Server) -> String? { ((body(server)["messages"] as? [[String: Any]])?.first)?["role"] as? String }
        #expect(firstRole(.openAI) == "developer" && firstRole(.deepSeek) == "system")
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

    @Test func eachAIKeepsItsOwnKey() {
        let accounts = Connection.Provider.allCases.map { Connection($0).keyAccount }
        #expect(Set(accounts).count == accounts.count)
    }

    @Test func withoutAKeyNothingIsSent() async throws {
        let keychain = Keychain(service: "app.samantha.tests.\(UUID().uuidString)")
        for provider in Connection.Provider.allCases {
            #expect(await collect(CurrentBrain(Connection(provider).brain(keychain: keychain))).error == .notConnected)
        }
    }

    @Test func settingsAreKeptWithoutTheKey() throws {
        let connection = Connection(.openAI, isSmart: true)
        let saved = try JSONEncoder().encode(connection)
        #expect(!String(decoding: saved, as: UTF8.self).contains("key"))
        #expect(try JSONDecoder().decode(Connection.self, from: saved) == connection)
    }

    @Test func aSavedChoiceThatNoLongerExistsMeansNoAI() {
        let old = Data(#"{"provider":"chatGPT","isSmart":false}"#.utf8)
        #expect((try? JSONDecoder().decode(Connection.self, from: old)) == nil)
    }
}
