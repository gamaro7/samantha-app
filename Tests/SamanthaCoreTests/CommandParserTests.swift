import Testing
@testable import SamanthaCore

@Suite struct CommandParserTests {
    @Test(arguments: [
        ("press #12", Action.press(control: 12)),
        ("click #12", .press(control: 12)),
        ("click 10 20", .click(x: 10, y: 20, .left)),
        ("click 10 20 right", .click(x: 10, y: 20, .right)),
        ("click 10 20 double", .click(x: 10, y: 20, .double)),
        (#"type #4 "hi \"you\"\nbye""#, .type(control: 4, text: "hi \"you\"\nbye")),
        (#"type #4 """#, .type(control: 4, text: "")),
        ("key cmd+t", .key(KeyCombo([.cmd], "t"))),
        ("key cmd+shift+return", .key(KeyCombo([.cmd, .shift], "return"))),
        ("key cmd++", .key(KeyCombo([.cmd], "+"))),
        ("scroll #3 down 600", .scroll(control: 3, .down, pixels: 600)),
        ("scroll up 200", .scroll(control: nil, .up, pixels: 200)),
        ("drag 1 2 3 4", .drag(fromX: 1, fromY: 2, toX: 3, toY: 4)),
        ("hover #7", .hover(control: 7)),
        (#"select #4 "Blue""#, .select(control: 4, option: "Blue")),
        ("read #9", .read(control: 9)),
        ("copy", .copy), ("paste", .paste), ("look", .look), ("clear", .clear),
        (#"open "Safari""#, .open("Safari")),
        (#"menu "File > Export as > PDF""#, .menu(["File", "Export as", "PDF"])),
        (#"window "Notes" left"#, .window(app: "Notes", .left)),
        ("wait 300", .wait(milliseconds: 300)),
        (#"write "Grok Build" "fix the test""#, .write(app: "Grok Build", text: "fix the test", send: false)),
        (#"write "Cursor" "go" send"#, .write(app: "Cursor", text: "go", send: true)),
        (#"say "Done.""#, .say("Done.")),
        (#"ask "Which one?""#, .ask("Which one?")),
        (#"done "Opened it""#, .done("Opened it")),
        (#"point #12 "Press this""#, .point(control: 12, label: "Press this")),
        ("circle 5 6 70", .circle(x: 5, y: 6, radius: 70)),
        ("arrow 1 2 3 4", .arrow(fromX: 1, fromY: 2, toX: 3, toY: 4)),
        (#"run "ls -la""#, .run("ls -la")),
    ])
    func reads(line: String, expected: Action) {
        #expect(CommandParser.parse(line) == .success(expected))
    }

    @Test(arguments: [
        "", "Press the button", "press", "press 12", "press #0", "press #-1", "press #12 #13", "press #1x",
        "PRESS #12", "click 10", "click #1 2", "click #12 right", "click 10 20 left", "click 10.5 20", "click -1 20", "click 99999 1",
        "click 10 20 right right", "type #4 hello", #"type #4 "unclosed"#, #"type #4 "a" "b""#, #"type "a" #4"#,
        #"type #4 "bad \x escape""#, #"type #4"joined""#, "key", "key cmd+", "key cmd+cmd+t", "key hyper+t",
        "key returns", "key cmd+t now", "scroll down", "scroll #3 600", "scroll down 0", "drag 1 2 3",
        #"menu "File""#, #"menu "File > ""#, #"window "Notes" top"#, "wait 0", "wait 60000", "wait 1.5",
        #"write "Cursor""#, #"write "Cursor" "go" now"#, #"write "Cursor" "" send"#, #"say """#, "look now",
        "circle 5 6 0", "```", "# heading", #"say "a" say "b""#, "rm -rf /", #"run """#,
    ])
    func refuses(line: String) {
        guard case .failure(let refusal) = CommandParser.parse(line) else {
            Issue.record("accepted: \(line)")
            return
        }
        #expect(refusal.line == line)
        #expect(!refusal.reason.isEmpty)
    }
}

@Suite struct CommandStreamTests {
    /// Feeds the text one character at a time, as the worst case of how it can arrive.
    private func events(_ text: String) -> [CommandStream.Event] {
        var stream = CommandStream()
        return text.flatMap { stream.add(String($0)) } + stream.finish()
    }

    @Test func actionsWaitForTheirWholeLine() {
        var stream = CommandStream()
        #expect(stream.add("press #1").isEmpty)
        #expect(stream.add("2\nkey ") == [.action(.press(control: 12))])
        #expect(stream.add("cmd+t\r\n\n") == [.action(.key(KeyCombo([.cmd], "t")))])
        #expect(stream.finish().isEmpty)
    }

    @Test func speechIsHandedOverBySentence() {
        var stream = CommandStream()
        #expect(stream.add("say \"Hello there. How") == [.sentence("Hello there.")])
        #expect(stream.add(" are you?").isEmpty)
        #expect(stream.add("\"").isEmpty)
        #expect(stream.add("\n") == [.sentence("How are you?"), .action(.say("Hello there. How are you?"))])
    }

    @Test(arguments: [
        ("Dr. Okafor called at 3.30. Call back?", ["Dr. Okafor called at 3.30.", "Call back?"]),
        ("It was J. Smith. Yes!  No… maybe", ["It was J. Smith.", "Yes!", "No…", "maybe"]),
        ("So do I. Really.", ["So do I.", "Really."]),
        ("One\\nline. She said \\\"go\\\". \\u00e9t\\u00e9 \\ud83d\\ude00. End", ["One\nline.", "She said \"go\".", "été 😀.", "End"]),
    ])
    func sentencesAreSplitWhereTheyEnd(text: String, expected: [String]) {
        let spoken = events("say \"\(text)\"\n").compactMap { if case .sentence(let s) = $0 { s } else { nil } }
        #expect(spoken == expected)
    }

    @Test func oneReplyGivesTheSameEventsHoweverItArrives() {
        let reply = "say \"On it. One moment.\"\npress #3\nnonsense\ndone \"Pressed it\""
        var whole = CommandStream()
        #expect(events(reply) == whole.add(reply) + whole.finish())
        #expect(events(reply).count == 6)
    }

    @Test func aBadLineIsReportedAndTheNextStillRead() {
        #expect(events("click here\nlook\n") == [
            .refused(.init(line: "click here", reason: "use: click X Y, then right or double if needed")), .action(.look),
        ])
    }
}
