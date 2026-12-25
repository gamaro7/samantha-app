import Foundation
import ImageIO
import SamanthaTesting
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private let model = LocalModel(name: "seeing:9b")

private func server(_ reply: FakeServer.Reply) -> EventStream { EventStream(session: FakeServer.session(reply)) }

private func typing(_ text: String, read: Int) -> FakeServer.Reply {
    let arguments = #"{\"control\":1,\"text\":\"\#(text)\"}"#
    return .init(chunks: [
        chunk(#""tool_calls":[{"index":0,"id":"c1","type":"function","function":{"name":"type","arguments":"\#(arguments)"}}]"#),
        chunk("", #""tool_calls""#, usage: #"{"prompt_tokens":\#(read),"completion_tokens":9}"#), "data: [DONE]\n\n",
    ])
}

private func trial(_ reply: FakeServer.Reply) async -> LocalTrial.Problem? {
    let brain = CompatibleBrain(.local(model), events: server(reply), key: nil, temperature: 0)
    do {
        _ = try await LocalTrial.run(brain, word: "PELICAN")
        return nil
    } catch { return error as? LocalTrial.Problem ?? .answered("\(error)") }
}

@Suite struct LocalTrialTests {
    @Test func aModelThatTypesTheWordFromTheScreenPasses() async {
        #expect(await trial(typing("PELICAN", read: 7_000)) == nil)
    }

    @Test func aServerThatCutsTheRequestShortIsCaught() async {
        #expect(await trial(typing("PELICAN", read: 4_096)) == .contextTooSmall(nil))
    }

    @Test func eachWrongAnswerIsNamed() throws {
        #expect(throws: Never.self) { try LocalTrial.judge([.action(.type(control: 3, text: "pelican."))], word: "PELICAN") }
        #expect(throws: LocalTrial.Problem.toolsIgnored) { try LocalTrial.judge([.sentence("The code word is Pelican.")], word: "PELICAN") }
        #expect(throws: LocalTrial.Problem.toolsIgnored) { try LocalTrial.judge([.action(.done("PELICAN"))], word: "PELICAN") }
        #expect(throws: LocalTrial.Problem.misread(word: "PELICAN", answer: "PELICANS")) { try LocalTrial.judge([.action(.type(control: 1, text: "PELICANS"))], word: "PELICAN") }
        #expect(throws: LocalTrial.Problem.misread(word: "PELICAN", answer: "")) { try LocalTrial.judge([], word: "PELICAN") }
    }

    @Test func whatTheServerSaysIsNamed() {
        func named(_ status: Int, _ message: String) -> LocalTrial.Problem { LocalTrial.problem(.failed(status: status, message: message)) }
        #expect(named(400, "Multimodal data provided, but model does not support multimodal requests.") == .cannotSee)
        #expect(named(400, "registry.ollama.ai/library/gemma3:270m does not support tools") == .toolsRefused)
        #expect(named(404, "model 'nothing-here:1b' not found") == .missingModel)
        #expect(named(403, "ollama cloud is disabled: remote model is unavailable") == .cloudOff)
        #expect(named(400, "the request exceeds the available context size, try increasing it") == .contextTooSmall(nil))
        #expect(named(400, "bad request") == .answered("bad request"))
        #expect(LocalTrial.problem(.unavailable) == .failedToLoad && LocalTrial.problem(.offline) == .noServer)
        #expect(LocalTrial.problem(.keyRejected, isCloud: true) == .cloudOff && LocalTrial.problem(.keyRejected) != .cloudOff)
    }

    @Test func theModelsComeFromTheServer() async throws {
        let listed = FakeServer.Reply(chunks: [#"{"object":"list","data":[{"id":"b:9b"},{"id":"a:4b"}]}"#])
        #expect(try await LocalTrial.models(at: model.server, events: server(listed)) == ["a:4b", "b:9b"])
        await #expect(throws: LocalTrial.Problem.noModels) { try await LocalTrial.models(at: model.server, events: server(.init(chunks: [#"{"data":[]}"#]))) }
        await #expect(throws: LocalTrial.Problem.noServer) { try await LocalTrial.models(at: model.server, events: server(.init(status: 503))) }
    }

    @Test func thePictureIsTheSizeOfAScreenshot() throws {
        let source = try #require(CGImageSourceCreateWithData(try LocalTrial.picture(showing: "PELICAN") as CFData, nil))
        let size = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(size[kCGImagePropertyPixelWidth] as? Int == ScreenMap.longEdge && size[kCGImagePropertyPixelHeight] as? Int == ScreenMap.longEdge * 10 / 16)
        #expect(!LocalTrial.screen.text.contains("PELICAN"))
    }

    @Test func theContextComesFromWhicheverServerAnswers() async {
        func context(_ reply: String) async -> Int? { await LocalTrial.context(of: model, events: server(.init(chunks: [reply]))) }
        #expect(await context(#"{"models":[{"name":"other:4b","context_length":4096},{"name":"seeing:9b","context_length":32768}]}"#) == 32_768)
        #expect(await LocalTrial.context(of: LocalModel(name: "seeing"), events: server(.init(chunks: [#"{"models":[{"name":"seeing:latest","context_length":8192}]}"#]))) == 8_192)
        #expect(await context(#"{"id":"seeing:9b","state":"loaded","max_context_length":262144,"loaded_context_length":8192}"#) == 8_192)
        #expect(await context(#"{"id":"seeing:9b","state":"not-loaded","max_context_length":131072}"#) == nil)
        #expect(await context(#"{"default_generation_settings":{"n_ctx":16384},"total_slots":1}"#) == 16_384)
        #expect(await LocalTrial.context(of: model, events: server(.init(status: 404))) == nil)
    }

    @Test func aModelWithLessThanTheLeastContextIsRefused() {
        #expect(throws: LocalTrial.Problem.contextTooSmall(8_192)) { try LocalTrial.check(context: 8_192) }
        #expect(throws: Never.self) { try LocalTrial.check(context: 32_768) }
        #expect(throws: LocalTrial.Problem.contextUnknown) { try LocalTrial.check(context: nil) }
    }

    @Test func aRequestToALocalModelDropsItsOldestExchangesToFit() {
        let history = (0..<400).flatMap { [TurnInput.Message(.user, "asked \($0) " + String(repeating: "a", count: 300)), .init(.assistant, "say \"answered \($0)\"")] }
        let input = TurnInput(instructions: "rules", history: history, text: "now", screenshot: .init(jpeg: Data([1])), needsThinking: true, tools: .mac)
        let (fitted, reply) = input.fitting(into: 32_768, replying: 16_384, atLeast: 8_192)
        #expect(fitted.history.count < history.count && fitted.history.first?.text.hasPrefix("asked ") == true && fitted.history.last == history.last)
        #expect(reply >= 8_192 && reply <= 16_384 && fitted.text == "now")
        let (all, fullReply) = input.fitting(into: 1_000_000, replying: 16_384, atLeast: 8_192)
        #expect(all.history.count == history.count && fullReply == 16_384)
        func sent(_ server: CompatibleBrain.Server, _ input: TurnInput) -> [String: Any] { CompatibleBrain(server, key: nil).body(input) }
        let local = sent(.local(LocalModel(name: "seeing:9b", context: 32_768, levels: ["on"])), input)
        #expect((local["messages"] as? [Any])?.count == (sent(.deepSeek, fitted)["messages"] as? [Any])?.count && local["max_tokens"] as? Int == reply)
        #expect((sent(.local(LocalModel(name: "seeing:9b", levels: ["on"])), input)["messages"] as? [Any])?.count == (local["messages"] as? [Any])?.count)
        #expect(sent(.deepSeek, input)["max_tokens"] as? Int == TurnInput.longestThinking)
    }

    @Test func theEarlierPictureIsTheFirstThingToGoWhenALocalModelIsShort() {
        let words = String(repeating: "The meeting is tomorrow afternoon. ", count: 500)
        let input = TurnInput(
            instructions: "rules", history: [.init(.user, words, screenshot: .init(jpeg: Data([9]))), .init(.assistant, "key cmd+w")], text: "now",
            screenshot: .init(jpeg: Data([1])))
        let (short, _) = input.fitting(into: 10_000, replying: 2_048, atLeast: 2_048), (roomy, _) = input.fitting(into: 32_768, replying: 2_048, atLeast: 2_048)
        #expect(short.history.count == 2 && short.history[0].text == words && short.history[0].screenshot == nil && short.screenshot != nil)
        #expect(roomy.history[0].screenshot != nil)
    }

    @Test func aTurnTooLongForTheModelLosesItsMiddle() {
        let text = "Now\n12:00\n\nResults\n" + String(repeating: "#12 cell \"B17\" = \"1,284.50\"\n", count: 3_000) + "\nUser said\n\"add the totals\""
        let (fitted, reply) = TurnInput(instructions: "rules", text: text, tools: .mac).fitting(into: 32_768, replying: 2_048, atLeast: 2_048)
        #expect(fitted.text.hasPrefix("Now\n12:00") && fitted.text.hasSuffix("User said\n\"add the totals\"") && fitted.text.contains("\n…\n"))
        #expect(fitted.text.utf8.count < text.utf8.count && reply == 2_048)
        #expect(TurnInput.cut("short", toTokens: 100) == "short" && TurnInput.cut(text, toTokens: 0) == "\n…\n")
    }

    @Test func numbersCountAsManyTokensAsTheyTake() {
        #expect(TurnInput.tokens(in: "Row 17: 1,284.50 | hello world") >= 17)
        let prose = String(repeating: "The meeting is tomorrow afternoon. ", count: 100)
        #expect(TurnInput.tokens(in: prose) < prose.utf8.count / 3)
        #expect(TurnInput.tokens(in: "🎉🎉") >= 4)
    }

    @Test func aLocalModelGetsItsOwnWordsAndNoKey() throws {
        let brain = CompatibleBrain(.local(model), key: nil, temperature: 0)
        let quick = brain.body(TurnInput(instructions: "fixed", text: "now", screenshot: .init(jpeg: Data([1]))))
        #expect(quick["model"] as? String == "seeing:9b" && quick["reasoning_effort"] as? String == "none" && quick["max_tokens"] as? Int == 2_048)
        #expect(quick["temperature"] as? Double == 0 && CompatibleBrain(.local(model), key: nil).body(TurnInput(instructions: "fixed", text: "now"))["temperature"] == nil)
        let messages = try #require(quick["messages"] as? [[String: Any]])
        let picture = try #require((messages.last?["content"] as? [[String: Any]])?.first?["image_url"] as? [String: String])
        #expect(messages.first?["role"] as? String == "system" && picture["detail"] == nil)
        #expect(Connection(.local, local: model).brain(key: nil).firstWordWait == .seconds(120) && Connection(.deepSeek).brain(key: "k").firstWordWait == nil)
    }

    @Test func aModelsSizeComesFromTheServerOrElseFromItsName() async {
        let shown = FakeServer.Reply(chunks: [#"{"details":{"parameter_size":"27.8B"}}"#])
        #expect(await LocalTrial.billions(of: model, events: server(shown)) == 27.8)
        #expect(await LocalTrial.billions(of: model, events: server(.init(status: 404))) == 9)
        #expect(await LocalTrial.billions(of: LocalModel(name: "phi4-mini"), events: server(.init(status: 404))) == nil)
    }

    @Test(arguments: [
        ("[false]", []), ("[false, true]", ["on"]), ("[true]", ["on"]), (#"[false, "low", "high", "max"]"#, ["low", "high", "max"]),
        (#"["low", "medium", "high"]"#, ["low", "medium", "high"]), ("[]", []),
    ])
    func ollamaSaysHowAModelCanThink(values: String, levels: [String]) async {
        let shown = #"{"details":{"parameter_size":"9B"},"thinking":{"values":\#(values),"default":true}}"#
        #expect(await LocalTrial.levels(of: model, events: server(.init(chunks: [shown]))) == levels)
    }

    @Test(arguments: [
        (#"{"allowed_options":["off","on"],"default":"on"}"#, ["on"]), (#"{"allowed_options":["off","low","medium","high"],"default":"low"}"#, ["low", "medium", "high"]),
        (#"{"allowed_options":["off"],"default":"off"}"#, []), ("null", []),
    ])
    func lmStudioSaysHowAModelCanThink(reasoning: String, levels: [String]) async {
        let other = #"{"key":"other:4b","loaded_instances":[],"capabilities":{"reasoning":{"allowed_options":["off","high"],"default":"off"}}}"#
        func listed(_ key: String, as instance: String) -> String {
            #"{"models":[\#(other),{"key":"\#(key)","loaded_instances":[{"id":"\#(instance)"}],"capabilities":{"vision":true,"reasoning":\#(reasoning)}}]}"#
        }
        #expect(await LocalTrial.levels(of: model, events: server(.init(chunks: [listed("seeing:9b", as: "seeing:9b:2")]))) == levels)
        #expect(await LocalTrial.levels(of: model, events: server(.init(chunks: [listed("maker/seeing", as: "seeing:9b")]))) == levels)
    }

    @Test func aServerThatSaysNothingOfThinkingCantAndOneThatIsAwayIsAskedLater() async {
        #expect(await LocalTrial.levels(of: model, events: server(.init(status: 404))) == [])
        #expect(await LocalTrial.levels(of: model, events: server(.init(status: 401))) == [])
        #expect(await LocalTrial.levels(of: model, events: server(.init(status: 503))) == nil)
    }

    @Test(arguments: [
        ("qwen3.5:9b", 9.0), ("gemma4:e4b", 4), ("qwen3.5:35b-a3b", 35), ("Qwen3.5-9B-4bit", 9), ("gemma3:270m", 0.27), ("llama3.2-vision:11b", 11), ("9.7B", 9.7),
    ])
    func aSizeIsReadFromAName(name: String, billions: Double) {
        #expect(LocalTrial.billions(in: name) == billions)
    }

    @Test func onlyAModelUnderTheBaselineIsSmall() throws {
        #expect(LocalModel.isSmall(9.7) && !LocalModel.isSmall(20) && !LocalModel.isSmall(27.8) && !LocalModel.isSmall(nil))
        let savedBefore = Data(#"{"server":"http://localhost:11434/v1","name":"seeing:9b"}"#.utf8)
        #expect(try JSONDecoder().decode(LocalModel.self, from: savedBefore) == model && model.context == nil)
    }

    @Test func aModelOnThisMacIsListedFirst() throws {
        #expect(Connection.Provider.allCases == [.local, .claude, .deepSeek, .openAI])
        #expect(try JSONDecoder().decode(Connection.self, from: Data(#"{"provider":"claude"}"#.utf8)) == Connection(.claude))
    }

    @Test func theChosenModelIsSavedWithTheConnection() throws {
        let connection = Connection(.local, level: "low", local: LocalModel(name: "seeing:9b", levels: ["low", "high"]))
        #expect(try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(connection)) == connection)
        #expect(Connection(.openAI, local: model).local == nil)
    }

    @Test func onlyAModelServedHereKeepsEverythingOnThisMac() throws {
        #expect(model.staysOnThisMac && !model.isCloud)
        #expect(LocalModel(name: "gemma4:31b-cloud").isCloud && !LocalModel(name: "gemma4:cloud").staysOnThisMac)
        #expect(!LocalModel(server: try #require(URL(string: "http://192.168.1.5:11434/v1")), name: "seeing:9b").staysOnThisMac)
        #expect(LocalModel(server: try #require(URL(string: "http://127.0.0.1:1234/v1")), name: "seeing:9b").staysOnThisMac)
    }
}
