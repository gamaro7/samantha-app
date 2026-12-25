import Foundation
import SamanthaTesting
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private typealias Server = CompatibleBrain.Server

private func brain(_ reply: FakeServer.Reply = .init(), _ server: Server = .deepSeek, level: String? = nil, temperature: Double? = nil) -> CompatibleBrain {
    CompatibleBrain(server, level: level, events: EventStream(session: FakeServer.session(reply)), key: "test", temperature: temperature)
}

func chunk(_ delta: String, _ ending: String = "null", usage: String = "null") -> String {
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

    @Test func otherServersSayItInAChunkOfItsOwn() async {
        let spent = #"data: {"choices":[],"usage":{"prompt_tokens":50,"completion_tokens":3,"prompt_tokens_details":{"cached_tokens":0}}}"# + "\n\n"
        let result = await collect(brain(.init(chunks: [word("hi"), chunk("", #""stop""#), spent, done])))
        #expect(result.error == nil)
        #expect(result.events == [.text("hi"), .usage(Usage(input: 50, output: 3))])
    }

    @Test func toolCallsArriveAsActionsAndWordsAsSpeech() async {
        func call(_ index: Int, _ fields: String) -> String { chunk(#""tool_calls":[{"index":\#(index),\#(fields)}]"#) }
        let chunks = [
            word("On it."), call(0, #""id":"c1","type":"function","function":{"name":"press","arguments":"{\"cont"}"#),
            call(0, #""function":{"arguments":"rol\": 3}"}"#), call(1, #""id":"c2","type":"function","function":{"name":"press","arguments":"{}"}"#),
            chunk("", #""tool_calls""#, usage: #"{"prompt_tokens":90,"completion_tokens":9}"#), done,
        ]
        let result = await collect(brain(.init(chunks: chunks)), actingInput)
        #expect(result.error == nil)
        #expect(result.events == [.text("say \"On it."), .text("\"\n"), .text("press #3\n"), .refused(badPress), .usage(Usage(input: 90, output: 9))])
    }

    @Test func aCallCutOffMidwayIsDropped() async {
        let chunks = [word("On it."), chunk(#""tool_calls":[{"index":0,"id":"c1","type":"function","function":{"name":"press","arguments":"{\"cont"}}]"#)]
        let result = await collect(brain(.init(chunks: chunks)), actingInput)
        #expect(result.error == .interrupted)
        #expect(result.events == [.text("say \"On it."), .text("\"\n")])
    }

    @Test func plainWordsAndTheEndCanShareAChunk() async {
        let result = await collect(brain(.init(chunks: [chunk(#""content":"hi""#, #""stop""#), done])))
        #expect(result.error == nil)
        #expect(result.events == [.text("hi")])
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
        func sent(_ server: Server, level: String? = nil, retry: Bool = false) -> [String?] {
            let body = brain(.init(), server, level: level).body(TurnInput(instructions: "fixed", text: "now", needsThinking: retry))
            return [(body["thinking"] as? [String: String])?["type"], body["reasoning_effort"] as? String, (body["max_tokens"] as? Int).map(String.init)]
        }
        let long = String(TurnInput.longestThinking)
        #expect(sent(.deepSeek) == ["disabled", nil, "2048"] && sent(.deepSeek, retry: true) == ["enabled", "low", long])
        #expect(sent(.deepSeek, level: "max") == ["enabled", "max", long] && sent(.deepSeek, level: "max", retry: true) == ["enabled", "max", long])

        func local(_ levels: [String]?) -> Server { .local(LocalModel(name: "small:4b", context: 65_536, levels: levels)) }
        for levels in [nil, []] as [[String]?] { #expect(sent(local(levels), retry: true) == [nil, "none", "2048"], "A model that can't think stays as it is") }
        #expect(sent(local(["on"])) == [nil, "none", "2048"] && sent(local(["on"]), retry: true) == [nil, "medium", "16384"])
        #expect(sent(local(["high", "ultra"]), retry: true) == [nil, "high", "16384"] && sent(local(["high", "ultra"]), level: "ultra") == [nil, "ultra", "16384"])
    }

    @Test func theScreenIsReadAtTheLowestTemperatureTheModelTakes() {
        let words = TurnInput(instructions: "fixed", text: "now"), picture = TurnInput(instructions: "fixed", text: "now", screenshot: .init(jpeg: Data("jpeg".utf8)))
        var list = words
        list.isSeeing = true
        for server in [Server.deepSeek, .local(LocalModel(name: "small"))] {
            #expect([picture, list].allSatisfy { brain(.init(), server).body($0)["temperature"] as? Double == 0 } && brain(.init(), server).body(words)["temperature"] == nil)
            #expect(brain(.init(), server, temperature: 1).body(picture)["temperature"] as? Double == 1)
        }
        #expect(brain(level: "low").body(picture)["temperature"] == nil)
    }

    @Test func aChosenTemperatureGoesOnlyWithTurnsThatDontThink() {
        let quick = TurnInput(instructions: "fixed", text: "now"), thinking = TurnInput(instructions: "fixed", text: "now", needsThinking: true)
        #expect(brain().body(quick)["temperature"] == nil)
        #expect(brain(temperature: 0).body(quick)["temperature"] as? Double == 0)
        #expect(brain(temperature: 0).body(thinking)["temperature"] == nil && brain(level: "low", temperature: 0).body(quick)["temperature"] == nil)
        var aside = thinking
        aside.isAside = true
        let short = brain(level: "max").body(aside)
        #expect(short["temperature"] as? Double == 0 && (short["thinking"] as? [String: String])?["type"] == "disabled", "The same short question gets the same answer, at once")
    }

    @Test func theInstructionsComeFirstAndThePictureLast() throws {
        let input = TurnInput(
            instructions: "fixed", history: [.init(.user, "a"), .init(.assistant, "b")], text: "now", screenshot: .init(jpeg: Data([1, 2, 3])))
        let messages = try #require(brain().body(input)["messages"] as? [[String: Any]])
        #expect(messages.map { $0["role"] as? String } == ["system", "user", "assistant", "user"])
        let content = try #require(messages.last?["content"] as? [[String: Any]])
        #expect(content.map { $0["type"] as? String } == ["text", "image_url"])
        #expect((content[1]["image_url"] as? [String: String])?["url"] == "data:image/jpeg;base64,AQID")
        #expect(brain().body(input)["tools"] == nil)
    }

    @Test func requestsThatActCarryTheToolsAndThePastCalls() throws {
        let body = brain().body(actingInput)
        #expect((body["tools"] as? [[String: Any]])?.count == Tools.compatible(.mac).count)
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.map { $0["role"] as? String } == ["system", "user", "assistant", "tool", "user"])
        let call = try #require((messages[2]["tool_calls"] as? [[String: Any]])?.first)
        #expect(messages[2]["content"] as? String == "Hi." && (call["function"] as? [String: Any])?["arguments"] as? String == #"{"control":3}"#)
        #expect(messages[3]["tool_call_id"] as? String == call["id"] as? String && messages[3]["content"] as? String == "done")
        let last = try #require(messages[4]["content"] as? [[String: Any]])
        #expect(last.map { $0["type"] as? String } == ["text", "image_url"] && last[0]["text"] as? String == "Screen\ny\n\nUser said\n\"go\"")
    }

    @Test func eachAIKeepsItsOwnKey() {
        let accounts = Connection.Provider.allCases.map { Connection($0).keyAccount }
        #expect(Set(accounts).count == accounts.count)
    }

    @Test func withoutAKeyNothingIsSent() async {
        for provider in Connection.Provider.allCases {
            #expect(await collect(CurrentBrain(Connection(provider).brain(key: nil))).error == .notConnected)
        }
    }

    @Test func settingsAreKeptWithoutTheKey() throws {
        let connection = Connection(.openAI, level: "high")
        let saved = try JSONEncoder().encode(connection), read = try JSONDecoder().decode(Connection.self, from: saved)
        #expect(!String(decoding: saved, as: UTF8.self).contains("key"))
        #expect(read == connection && read.level == "high")
    }

    @Test func aLevelCountsOnlyWhereTheAIHasIt() throws {
        #expect(Connection(.deepSeek).levels == ["low", "high", "max"] && Connection(.deepSeek).level == nil)
        #expect(Connection(.claude, level: "medium").level == "medium" && Connection(.deepSeek, level: "medium").level == nil)
        let local = Connection(.local, level: "low", local: LocalModel(name: "small:4b"))
        #expect(local.levels.isEmpty && local.level == nil)
        var asked = local
        asked.local?.levels = ["low", "high"]
        #expect(asked.level == "low", "It waits until the model says what it has")
        asked.local?.levels = ["on"]
        #expect(asked.level == nil)
    }

    @Test(arguments: [("true", "low"), ("false", nil)] as [(String, String?)])
    func theOldChoiceOfFastOrSmartIsKept(isSmart: String, level: String?) throws {
        let old = Data(#"{"provider":"deepSeek","isSmart":\#(isSmart)}"#.utf8)
        #expect(try JSONDecoder().decode(Connection.self, from: old) == Connection(.deepSeek, level: level))
    }

    @Test func aSavedChoiceThatNoLongerExistsMeansNoAI() {
        let old = Data(#"{"provider":"chatGPT","isSmart":false}"#.utf8)
        #expect((try? JSONDecoder().decode(Connection.self, from: old)) == nil)
    }
}
