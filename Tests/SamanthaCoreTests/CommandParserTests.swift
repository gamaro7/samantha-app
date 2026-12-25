import Foundation
import Testing
@testable import SamanthaCore

@Suite struct CommandParserTests {
    @Test(arguments: [
        ("press #12", Action.press(control: 12)),
        ("click 10 20", .click(x: 10, y: 20, .left)),
        ("click 10 20 right", .click(x: 10, y: 20, .right)),
        ("click 10 20 double", .click(x: 10, y: 20, .double)),
        (#"type #4 "hi \"you\"\nbye""#, .type(control: 4, text: "hi \"you\"\nbye")),
        (#"type #4 """#, .type(control: 4, text: "")),
        ("key cmd+t", .key(KeyCombo([.cmd], "t"))),
        ("key cmd+shift+return", .key(KeyCombo([.cmd, .shift], "return"))),
        ("key cmd++", .key(KeyCombo([.cmd], "+"))),
        ("key cmd+bracketleft", .key(KeyCombo([.cmd], "["))),
        ("key cmd+RightBracket", .key(KeyCombo([.cmd], "]"))),
        ("key cmd+left_bracket", .key(KeyCombo([.cmd], "["))),
        ("key cmd+shift+comma", .key(KeyCombo([.cmd, .shift], ","))),
        ("key cmd+minus", .key(KeyCombo([.cmd], "-"))),
        ("key cmd+plus", .key(KeyCombo([.cmd], "+"))),
        ("key escape", .key(KeyCombo([], "esc"))),
        ("key ArrowDown", .key(KeyCombo([], "down"))),
        ("key cmd+backspace", .key(KeyCombo([.cmd], "delete"))),
        ("key page_down", .key(KeyCombo([], "pagedown"))),
        ("scroll #3 down 600", .scroll(control: 3, .down, pixels: 600)),
        ("scroll up 200", .scroll(control: nil, .up, pixels: 200)),
        ("glide down 80", .glide(control: nil, Glide(.down, speed: 80))),
        ("glide #3 right 240 to 62.5%", .glide(control: 3, Glide(.right, speed: 240, goal: 62.5))),
        ("glide down to 50%", .glide(control: nil, Glide(.down, goal: 50))),
        ("drag 1 2 3 4", .drag(fromX: 1, fromY: 2, toX: 3, toY: 4)),
        ("hover #7", .hover(control: 7)),
        (#"select #4 "Blue""#, .select(control: 4, option: "Blue")),
        ("slide #12 to 61%", .slide(control: 12, percent: 61)), ("slide #3 to 0%", .slide(control: 3, percent: 0)), ("slide #3 to 100%", .slide(control: 3, percent: 100)),
        ("slide #12 to 61.4%", .slide(control: 12, percent: 61.4)), ("slide #12 to 0.5%", .slide(control: 12, percent: 0.5)),
        ("read #9", .read(control: 9)),
        ("copy", .copy), ("paste", .paste), ("look", .look), ("clear", .clear),
        (#"open "Safari""#, .open("Safari")),
        ("settings", .settings(nil)), (#"settings "Control""#, .settings(.control)),
        (#"menu "File > Export as > PDF""#, .menu(["File", "Export as", "PDF"])),
        (#"window "Notes" left"#, .window(app: "Notes", .left)), (#"window "TV" fullscreen"#, .window(app: "TV", .fullScreen)),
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
        (#"find "message input""#, .find("message input")),
        (#"goal "Send Amy the report" "press Send""#, .goal("Send Amy the report", left: "press Send")),
        (#"goal "Send Amy the report" """#, .goal("Send Amy the report", left: "")),
        ("until 2026-03-02T18:00", .until("2026-03-02T18:00")), ("until 2026-03-02", .until("2026-03-02")), ("face yourself", .face(.show)), ("face their-screen", .face(.hide)),
        ("history 2026-03-02 2026-03-02", .history(from: "2026-03-02", to: "2026-03-02", search: "")),
        (#"history 2026-03-01T22:00 2026-03-02T07:30 "Amy""#, .history(from: "2026-03-01T22:00", to: "2026-03-02T07:30", search: "Amy")),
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
        "face", "face rest", "face yourself now", "face show", "face hide", "until", "until midnight", "until 2026-03-02T18:00 2026-03-03", "until 2026-02-30", "history", "history 2026-03-02", "history yesterday today", "history 2026-03-03 2026-03-02", "history 2026-02-30 2026-03-02",
        "history 2026-03-02T24:00 2026-03-03", #"history "2026-03-02" "2026-03-02""#, "history 2026-03-02 2026-03-02 Amy",
        "slide #12 to 101%", "slide #12 to 61", "slide #12 61%", "slide 12 to 61%", "slide #12 to -5%", "slide #12 to 61.45%", "slide #12 to 100.1%", "slide #12 to .5%",
        "slide #12 to 61.%", "slide #12 to 1000%", "slide #12 to 61% now",
        #"slide "the volume slider" to 41%"#, "slide to 61%",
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

@Suite struct LocalTimeTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    @Test func aDateIsTheWholeDayAndATimeItsWholeMinute() {
        #expect(LocalTime.span(from: "2026-03-02", to: "2026-03-02", calendar: calendar) == date(2)..<date(3))
        #expect(LocalTime.span(from: "2026-03-02T09:15", to: "2026-03-02 18:00", calendar: calendar) == date(2, 9, 15)..<date(2, 18, 1))
        #expect(LocalTime.span(from: "2026-03-02T09:00", to: "2026-03-02T09:00", calendar: calendar) == date(2, 9)..<date(2, 9, 1))
        #expect(LocalTime.span(from: "2026-03-03", to: "2026-03-02", calendar: calendar) == nil)
    }

    @Test func nowIsWrittenTheSameWayItIsRead() {
        #expect(LocalTime.now(date(5, 10, 4), calendar: calendar) == "Thursday 2026-03-05 10:04")
        #expect(LocalTime.short(date(5, 22, 9), calendar: calendar) == "2026-03-05 22:09")
    }

    @Test func theTimeApartIsWorkedOutInDaysHoursAndMinutes() {
        #expect(LocalTime.apart(date(5, 8), date(5, 17, 50), calendar: calendar) == "9 hours 50 minutes")
        #expect(LocalTime.apart(date(5, 9), date(3, 8), calendar: calendar) == "2 days 1 hour")
        #expect(LocalTime.apart(date(5, 8), date(5, 8), calendar: calendar) == "less than a minute")
    }

    @Test func howLongUntilOrSinceATime() {
        let now = date(5, 21, 40).addingTimeInterval(35)
        func until(_ text: String) -> String? { LocalTime.until(text, now: now, calendar: calendar) }
        #expect(until("2026-03-06T00:00") == "2 hours 20 minutes from now")
        #expect(until("2026-03-05T20:39") == "1 hour 1 minute ago")
        #expect(until("2026-03-05 21:40") == "now")
        #expect(until("2026-03-05") == "today")
        #expect(until("2026-03-06") == "1 day from now")
        #expect(until("2026-02-05") == "28 days ago")
        #expect(until("2026-04-17T00:00") == "43 days from now")
        #expect(until("2026-03-03T00:00") == "2 days ago")
        #expect(until("2026-03-05T00:00") == "21 hours 40 minutes ago")
        #expect(until("2026-03-07T18:00") == "1 day 20 hours 20 minutes from now")
        #expect(until("midnight") == nil)
    }
}

@Suite struct CommandStreamTests {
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
