import Foundation
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

@Suite struct ToolsTests {
    @Test func everyAIGetsTheSameToolsInItsOwnShape() throws {
        let compatible = Tools.compatible(.macAndShell), openAI = Tools.openAI(.macAndShell), anthropic = Tools.anthropic(.macAndShell)
        let names = openAI.compactMap { $0["name"] as? String }
        #expect(Set(names).count == openAI.count && names.contains("run"))
        #expect(names == anthropic.compactMap { $0["name"] as? String })
        #expect(names == compatible.compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
        #expect(!Tools.openAI(.mac).contains { $0["name"] as? String == "run" })
        #expect(Tools.anthropic(.mac).count == anthropic.count - 1 && Tools.compatible(.mac).count == compatible.count - 1)
        for (nested, (tool, same)) in zip(compatible, zip(openAI, anthropic)) {
            let parameters = try #require(tool["parameters"] as? [String: Any])
            #expect(tool["strict"] as? Bool == false, "Unless told so, OpenAI asks for every optional field")
            #expect(Tools.json(try #require((nested["function"] as? [String: Any])?["parameters"] as? [String: Any])) == Tools.json(parameters))
            let properties = try #require(parameters["properties"] as? [String: Any])
            let required = try #require(parameters["required"] as? [String])
            #expect(Set(required).isSubset(of: properties.keys))
            #expect(Tools.json(parameters) == Tools.json(try #require(same["input_schema"] as? [String: Any])))
            #expect(same["eager_input_streaming"] as? Bool == true)
        }
    }

    @Test(arguments: [
        ("press", #"{"control": 12}"#, "press #12"),
        ("slide", #"{"control": 12, "percent": 61}"#, "slide #12 to 61%"),
        ("slide", #"{"control": 12, "percent": 40.9}"#, "slide #12 to 40.9%"), ("slide", #"{"control": 12, "percent": 61.44}"#, "slide #12 to 61.4%"),
        ("type", #"{"control": 4, "text": "say \"hi\"\nthen go"}"#, #"type #4 "say \"hi\"\nthen go""#),
        ("write", #"{"app": "WhatsApp", "text": "On my way", "send": true}"#, #"write "WhatsApp" "On my way" send"#),
        ("write", #"{"app": "Grok Build", "text": "Fix it", "send": false}"#, #"write "Grok Build" "Fix it""#),
        ("scroll", #"{"direction": "down", "pixels": 600}"#, "scroll down 600"),
        ("scroll", #"{"direction": "up", "pixels": 300, "control": 3}"#, "scroll #3 up 300"),
        ("scroll", #"{"direction": "down", "pace": "slow"}"#, "glide down 80"),
        ("scroll", #"{"direction": "right", "pace": "fast", "control": 3}"#, "glide #3 right 900"),
        ("scroll", #"{"direction": "down", "pace": "gentle"}"#, "glide down 80"), ("scroll", #"{"direction": "down", "pace": "Very slowly"}"#, "glide down 40"),
        ("scroll", #"{"direction": "down", "pace": "whatever suits"}"#, "glide down 240"),
        ("scroll", #"{"direction": "down", "percent": 50}"#, "glide down to 50%"),
        ("scroll", #"{"direction": "up", "pace": "steady", "percent": 12.5}"#, "glide up 240 to 12.5%"),
        ("key", #"{"keys": "cmd+shift+t"}"#, "key cmd+shift+t"),
        ("menu", #"{"path": "File > Export"}"#, #"menu "File > Export""#),
        ("click", #"{"x": 10, "y": 20, "button": "double"}"#, "click 10 20 double"),
        ("done", #"{"summary": "Sent"}"#, #"done "Sent""#),
        ("look", "{}", "look"),
        ("look", "", "look"),
        ("history", #"{"from": "2026-03-02", "to": "2026-03-04T18:30", "search": "Amy"}"#, #"history 2026-03-02 2026-03-04T18:30 "Amy""#),
        ("history", #"{"from": "2026-03-02", "to": "2026-03-02"}"#, "history 2026-03-02 2026-03-02"),
        ("until", #"{"time": "2026-03-02T18:00"}"#, "until 2026-03-02T18:00"), ("face", #"{"show": "yourself"}"#, "face yourself"),
    ])
    func callsBecomeActions(name: String, arguments: String, line: String) throws {
        #expect(try Tools.action(.init(name: name, arguments: arguments)).get().line == line)
    }

    @Test(arguments: [
        ("press", "{}", "press {}", "press needs control"), ("type", #"{"control": 4}"#, #"type {"control":4}"#, "type needs control: The control's number"),
        ("open", "not\njson", "open not json", "open needs target"), ("fly", "{}", "fly {}", "there is no tool called fly"),
        ("history", #"{"from": "2026-03-02"}"#, #"history {"from":"2026-03-02"}"#, "history needs from"),
        ("history", #"{"from": "2026-03-04", "to": "2026-03-02"}"#, #"history {"from":"2026-03-04","to":"2026-03-02"}"#, "to: End"),
        ("history", #"{"from": "yesterday", "to": "today"}"#, #"history {"from":"yesterday","to":"today"}"#, "like 2026-03-02"),
        ("until", #"{"time": "midnight"}"#, #"until {"time":"midnight"}"#, "Like 2026-03-02T18:00"),
        ("wait", #"{"milliseconds": 60000}"#, #"wait {"milliseconds":60000}"#, "Up to 10000"),
        ("slide", #"{"control": 12, "percent": 140}"#, #"slide {"control":12,"percent":140}"#, "percent: 0 to 100, up to one decimal, like 61.4"),
        ("slide", #"{"percent": 40}"#, #"slide {"percent":40}"#, "slide needs control"),
    ])
    func aCallThatCanNotBeDoneSaysWhatItNeeds(name: String, arguments: String, line: String, reason: String) {
        guard case .failure(let refusal) = Tools.action(.init(name: name, arguments: arguments)) else {
            Issue.record("Accepted \(name) \(arguments)")
            return
        }
        #expect(refusal.line == line)
        #expect(refusal.reason.contains(reason))
    }

    @Test func aReplyIsReadAsSpeechAndActions() {
        var reply = Tools.Reply(usesTools: true), stream = CommandStream(), events: [CommandStream.Event] = []
        var refused: [CommandParser.Refusal] = []
        let first = reply.speak("\n\n") + reply.speak("On it. ") + reply.speak("Say \"hi\".")
        let acted = reply.act(.init(name: "press", arguments: #"{"control":3}"#)) + reply.act(.init(name: "press", arguments: "{}"))
        for event in first + acted + reply.speak(" ") + reply.speak("Done.") + reply.pause() {
            switch event {
            case .text(let text): events += stream.add(text)
            case .refused(let refusal): refused.append(refusal)
            default: break
            }
        }
        #expect(events == [
            .sentence("On it."), .sentence("Say \"hi\"."), .action(.say("On it. Say \"hi\".")), .action(.press(control: 3)),
            .sentence("Done."), .action(.say("Done.")),
        ])
        #expect(refused.map(\.line) == ["press {}"])
        #expect(stream.finish().isEmpty)
    }

    @Test func aSlideTakesAShareWithADecimal() throws {
        let slide = try #require(Tools.openAI(.mac).first { $0["name"] as? String == "slide" })
        let parameters = try #require(slide["parameters"] as? [String: Any])
        #expect((parameters["required"] as? [String])?.sorted() == ["control", "percent"])
        #expect(((parameters["properties"] as? [String: Any])?["percent"] as? [String: Any])?["type"] as? String == "number")
    }

    @Test func withoutToolsTheWordsGoAsTheyCame() {
        var reply = Tools.Reply(usesTools: false)
        #expect(reply.speak("\nhi") == [.text("\nhi")] && reply.pause().isEmpty)
    }

    private func user(_ turn: Tools.Turn) -> (text: String, answers: [Tools.Answer])? {
        if case .user(let text, let answers, _) = turn { (text, answers) } else { nil }
    }

    private func assistant(_ turn: Tools.Turn) -> (spoken: String, uses: [Tools.Use])? {
        if case .assistant(let spoken, let uses) = turn { (spoken, uses) } else { nil }
    }

    @Test func thePictureOfThePageSheLeftGoesWithItsOwnTurnToEveryAI() throws {
        let input = TurnInput(
            instructions: "fixed", history: [.init(.user, "a", screenshot: .init(jpeg: Data([9]))), .init(.assistant, "key cmd+w")], text: "now",
            screenshot: .init(jpeg: Data([1])), tools: .mac)
        func pictures(_ body: [String: Any]) throws -> [String] {
            try #require((body["messages"] ?? body["input"]) as? [[String: Any]]).filter { $0["role"] as? String == "user" }.map { message in
                let parts = message["content"] as? [[String: Any]] ?? []
                return parts.compactMap { part in
                    part["image_url"] as? String ?? (part["image_url"] as? [String: String])?["url"] ?? (part["source"] as? [String: String])?["data"]
                }.joined()
            }
        }
        #expect(try pictures(OpenAIBrain(key: nil).body(input)) == ["data:image/jpeg;base64,CQ==", "data:image/jpeg;base64,AQ=="])
        #expect(try pictures(CompatibleBrain(.deepSeek, key: nil).body(input)) == ["data:image/jpeg;base64,CQ==", "data:image/jpeg;base64,AQ=="])
        #expect(try pictures(ClaudeBrain(key: nil).body(input)) == ["CQ==", "AQ=="])
        #expect(Usage(brokenOff: input, after: 0).input > 2_400, "Both pictures count towards the daily limit")
    }

    @Test func pastRoundsBecomeToolCallsAndTheirResultsLeaveTheText() throws {
        let history: [TurnInput.Message] = [
            .init(.user, "Screen\nApp: \"Finder\"\n\nUser said\n\"tell Amy\""),
            .init(.assistant, "say \"On it.\"\nopen \"WhatsApp\""),
            .init(.user, "Screen\nApp: \"WhatsApp\"\n\nResults\nopen \"WhatsApp\": done\n\nUser said\n\"tell Amy\""),
            .init(.assistant, "press #3"),
        ]
        let turns = Tools.turns(history + [.init(.user, "Screen\nx\n\nResults\npress #3: failed. It's off\n\nUser said\n\"tell Amy\"")], offering: .mac)
        #expect(turns.count == 5)
        let first = try #require(assistant(turns[1]))
        #expect(first.spoken == "On it." && first.uses.map(\.name) == ["open"] && Tools.json(first.uses[0].input) == #"{"target":"WhatsApp"}"#)
        let second = try #require(user(turns[2]))
        #expect(second.answers == [.init(id: first.uses[0].id, result: "done")])
        #expect(second.text == "Screen\nApp: \"WhatsApp\"\n\nUser said\n\"tell Amy\"")
        let last = try #require(user(turns[4]))
        #expect(last.answers.map(\.result) == ["failed. It's off"] && last.text == "Screen\nx\n\nUser said\n\"tell Amy\"")
        #expect(first.uses[0].id != (try #require(assistant(turns[3]))).uses[0].id)
    }

    @Test func aResultOverSeveralLinesStaysWithItsCall() throws {
        let history: [TurnInput.Message] = [
            .init(.user, "Screen\nx\n\nUser said\n\"what did I tell Amy\""),
            .init(.assistant, #"history 2026-03-04 2026-03-04 "Amy""#),
        ]
        let found = "2026-03-04 09:00 The user: tell Amy I'm late\n\n2026-03-04 09:01 Samantha did: Sent a message in WhatsApp"
        let paused = "The user used the mouse or keyboard, so you were paused."
        let results = [Snapshot.result(of: #"history 2026-03-04 2026-03-04 "Amy""#, "\n" + found), paused]
        let text = Snapshot.turn("what did I tell Amy", on: "x", results: results)
        let last = try #require(user(Tools.turns(history + [.init(.user, text)], offering: .mac)[2]))
        #expect(last.answers.map(\.result) == [found])
        #expect(last.text == Snapshot.turn("what did I tell Amy", on: "x", results: [paused]))
    }

    @Test func aLongCallIsFoundByItsShortenedLine() throws {
        let line = "type #3 \"" + String(repeating: "a", count: 110) + "\""
        let history: [TurnInput.Message] = [.init(.user, "Screen\nx\n\nUser said\n\"go\""), .init(.assistant, line)]
        #expect(line.count == 120)
        let text = Snapshot.turn("go", on: "x", results: [Snapshot.result(of: line, "done")])
        #expect(try #require(user(Tools.turns(history + [.init(.user, text)], offering: .mac)[2])).answers.map(\.result) == ["done"])
    }

    @Test func resultsNotFromACallStayInTheText() throws {
        let history: [TurnInput.Message] = [.init(.user, "Screen\nx\n\nUser said\n\"tell Grok\""), .init(.assistant, #"write "Grok" "go""#)]
        let text = "Screen\nx\n\nResults\nGrok answered: All tests pass\n\nUser said\n\"\""
        let last = try #require(user(Tools.turns(history + [.init(.user, text)], offering: .mac)[2]))
        #expect(last.text == text && last.answers.map(\.result) == ["done"])
    }

    @Test func aRefusedCallIsShownWithWhatWentWrong() throws {
        let history: [TurnInput.Message] = [.init(.user, "Screen\nx\n\nUser said\n\"go\""), .init(.assistant, "press {}\nfly {}")]
        let text = "Screen\nx\n\nResults\npress {}: not understood, press needs control\n\nUser said\n\"go\""
        let turns = Tools.turns(history + [.init(.user, text)], offering: .mac)
        let call = try #require(assistant(turns[1]))
        #expect(call.uses.map(\.name) == ["press"] && call.uses[0].input.isEmpty)
        #expect(try #require(user(turns[2])).answers.map(\.result) == ["not understood, press needs control"])
    }

    @Test func aToolNoLongerOfferedLeavesItsCallOut() throws {
        let history: [TurnInput.Message] = [.init(.user, "Screen\nx\n\nUser said\n\"list files\""), .init(.assistant, "say \"Here.\"\nrun \"ls\"")]
        let text = "Screen\nx\n\nResults\nrun \"ls\": a.txt\n\nUser said\n\"thanks\""
        let turns = Tools.turns(history + [.init(.user, text)], offering: .mac)
        #expect(try #require(assistant(turns[1])).uses.isEmpty && user(turns[2])?.text == text)
        #expect(try #require(assistant(Tools.turns(history + [.init(.user, text)], offering: .macAndShell)[1])).uses.map(\.name) == ["run"])
    }

    @Test func aFinishedTaskIsAnsweredSoTheNextRequestCanFollow() throws {
        let history: [TurnInput.Message] = [
            .init(.user, "Screen\nx\n\nUser said\n\"text Amy\""), .init(.assistant, "done \"Opened WhatsApp, Pressed Amy\"\nsay \"Sent.\""),
        ]
        let turns = Tools.turns(history + [.init(.user, "Screen\nx\n\nUser said\n\"thanks\"")], offering: .mac)
        let done = try #require(assistant(turns[1]))
        #expect(done.spoken == "Sent." && done.uses.map(\.name) == ["done"])
        #expect(try #require(user(turns[2])).answers == [.init(id: done.uses[0].id, result: "done")])
    }
}
