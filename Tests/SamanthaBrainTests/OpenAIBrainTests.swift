import Foundation
import SamanthaTesting
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private func brain(_ chunks: String..., status: Int = 200, level: String? = nil) -> OpenAIBrain {
    let reply = FakeServer.Reply(status: status, headers: ["retry-after": "12"], chunks: chunks)
    return OpenAIBrain(level: level, events: EventStream(session: FakeServer.session(reply)), key: "test")
}

private func event(_ type: String, _ fields: String = "") -> String {
    "event: \(type)\ndata: {\"type\":\"\(type)\",\"sequence_number\":2\(fields.isEmpty ? "" : ",\(fields)")}\n\n"
}
private func word(_ text: String) -> String {
    event("response.output_text.delta", #""item_id":"msg_1","output_index":0,"content_index":0,"delta":"\#(text)""#)
}
private func item(_ step: String, _ item: String) -> String { event("response.output_item.\(step)", #""output_index":0,"item":\#(item)"#) }
private func call(_ arguments: String, status: String = "completed") -> String {
    #"{"type":"function_call","id":"fc_1","call_id":"call_1","name":"press","arguments":"\#(arguments)","status":"\#(status)"}"#
}
private let created = event("response.created", #""response":{"id":"resp_1","status":"in_progress","usage":null}"#)
private let spent = #""usage":{"input_tokens":900,"input_tokens_details":{"cached_tokens":832},"output_tokens":70,"output_tokens_details":{"reasoning_tokens":64},"total_tokens":970}"#
private let completed = event("response.completed", #""response":{"id":"resp_1","status":"completed",\#(spent)}"#)
private let usage = BrainEvent.usage(Usage(input: 900, cachedInput: 832, output: 70))
private func incomplete(_ reason: String) -> String {
    event("response.incomplete", #""response":{"status":"incomplete","incomplete_details":{"reason":"\#(reason)"},\#(spent)}"#)
}

@Suite struct OpenAIBrainTests {
    @Test func wordsArriveInOrderAfterTheThinking() async {
        let thought = #"{"type":"reasoning","id":"rs_1","summary":[]}"#, message = #"{"type":"message","id":"msg_1","role":"assistant","content":[]}"#
        let result = await collect(brain(
            created, item("added", thought), item("done", thought), item("added", message), word("press"), word(" #1\\n"), item("done", message), completed))
        #expect(result.error == nil)
        #expect(result.events == [.thinking, .text("press"), .text(" #1\n"), usage])
    }

    @Test func toolCallsArriveAsActionsAndWordsAsSpeech() async {
        let piece = event("response.function_call_arguments.delta", #""item_id":"fc_1","output_index":1,"delta":"{\"cont""#)
        let result = await collect(brain(
            created, word("On it."), item("done", #"{"type":"message","id":"msg_1"}"#), item("added", call("", status: "in_progress")), piece,
            item("done", call(#"{\"control\": 3}"#)), item("done", call("{}")), completed), actingInput)
        #expect(result.error == nil)
        #expect(result.events == [.text("say \"On it."), .text("\"\n"), .text("press #3\n"), .refused(badPress), usage])
    }

    @Test func aCallCutOffMidwayIsDropped() async {
        let open = item("added", call("", status: "in_progress")), half = item("done", call(#"{\"cont"#, status: "incomplete"))
        let broken = await collect(brain(word("On it."), open), actingInput)
        #expect(broken.error == .interrupted && broken.events == [.text("say \"On it."), .text("\"\n")])
        let cut = await collect(brain(word("On it."), open, half, incomplete("max_output_tokens")), actingInput)
        #expect(cut.error == .cutOff && cut.events == [.text("say \"On it."), .text("\"\n"), usage])
    }

    @Test func aReplyThatDidNotEndNormallyThrows() async {
        func error(_ last: String) async -> BrainError? { await collect(brain(word("press"), last)).error }
        #expect(await error("") == .interrupted)
        #expect(await error(incomplete("max_output_tokens")) == .cutOff)
        #expect(await error(incomplete("content_filter")) == .declined)
        #expect(await error(event("response.refusal.delta", #""delta":"I can't help with that""#)) == .declined)
        func failed(_ code: String) -> String { event("response.failed", #""response":{"status":"failed","error":{"code":"\#(code)","message":"bad"},"usage":null}"#) }
        #expect(await error(failed("server_error")) == .unavailable)
        #expect(await error(failed("rate_limit_exceeded")) == .limitReached(retryAfter: nil))
        #expect(await error(failed("invalid_prompt")) == .failed(status: 200, message: "bad"))
        #expect(await error(event("error", #""code":"server_is_overloaded","message":"busy","param":null"#)) == .unavailable)
        #expect(await error(event("error", #""error":{"type":"insufficient_quota","code":"insufficient_quota","message":"bad"}"#)) == .noCredit)
    }

    @Test func refusedRequestsAreNamed() async {
        func error(_ status: Int, _ code: String) async -> BrainError? {
            await collect(brain(#"{"error":{"code":"\#(code)","type":"x","message":"bad","param":null}}"#, status: status)).error
        }
        #expect(await error(401, "invalid_api_key") == .keyRejected)
        #expect(await error(429, "rate_limit_exceeded") == .limitReached(retryAfter: 12))
        #expect(await error(429, "credit_balance_exhausted") == .noCredit)
        #expect(await error(503, "server_is_overloaded") == .unavailable)
        #expect(await error(400, "x") == .failed(status: 400, message: "bad"))
    }

    @Test func eachModelGetsItsOwnEffort() {
        func sent(level: String? = nil, retry: Bool = false, isAside: Bool = false) -> [String?] {
            var input = TurnInput(instructions: "fixed", text: "now", needsThinking: retry)
            input.isAside = isAside
            let body = brain(level: level).body(input)
            return [body["model"] as? String, (body["reasoning"] as? [String: String])?["effort"], (body["max_output_tokens"] as? Int).map(String.init)]
        }
        let quick = [OpenAIBrain.quick, "none", "2048"], long = String(TurnInput.longestThinking)
        #expect(sent() == quick && sent(level: "max", retry: true, isAside: true) == quick)
        #expect(sent(level: "xhigh") == [OpenAIBrain.thinking, "xhigh", long] && sent(level: "xhigh", retry: true) == sent(level: "xhigh"))
        #expect(sent(retry: true) == [OpenAIBrain.thinking, "low", long])
        let body = brain().body(TurnInput(instructions: "fixed", text: "now"))
        #expect(body["store"] as? Bool == false && body["stream"] as? Bool == true && body["temperature"] == nil)
    }

    @Test func theInstructionsComeFirstAndThePictureBeforeTheWords() throws {
        let input = TurnInput(
            instructions: "fixed", history: [.init(.user, "a"), .init(.assistant, "b")], text: "now", screenshot: .init(jpeg: Data([1, 2, 3])))
        let body = brain().body(input), items = try #require(body["input"] as? [[String: Any]])
        #expect(items.map { $0["role"] as? String } == ["developer", "user", "assistant", "user"])
        #expect(items[0]["content"] as? String == "fixed" && items[2]["content"] as? String == "b")
        let content = try #require(items[3]["content"] as? [[String: String]])
        #expect(content.map { $0["type"] } == ["input_image", "input_text"])
        #expect(content[0]["image_url"] == "data:image/jpeg;base64,AQID" && content[1]["text"] == "now")
        #expect(body["tools"] == nil)
    }

    @Test func requestsThatActCarryTheToolsAndThePastCalls() throws {
        let body = brain().body(actingInput), items = try #require(body["input"] as? [[String: Any]])
        #expect((body["tools"] as? [[String: Any]])?.count == Tools.openAI(.mac).count)
        #expect(items.map { $0["role"] as? String ?? $0["type"] as? String } == ["developer", "user", "assistant", "function_call", "function_call_output", "user"])
        #expect(items[2]["content"] as? String == "Hi.")
        #expect(items[3]["name"] as? String == "press" && items[3]["arguments"] as? String == #"{"control":3}"#)
        #expect(items[4]["call_id"] as? String == items[3]["call_id"] as? String && items[4]["output"] as? String == "done")
    }
}
