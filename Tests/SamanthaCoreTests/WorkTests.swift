import Foundation
import Testing
@testable import SamanthaCore

@Suite struct WorkTests {
    @Test(arguments: [
        "press #7", "click 300 200", "click 300 200 right", "click 300 200 double", #"type #4 "Hello, \"you\" > a/b""#, "key cmd+shift+t", "scroll down 400", "scroll #3 up 200",
        "drag 1 2 3 4", "hover #9", #"select #2 "Two""#, "read #5", "copy", "paste", #"open "Safari""#, #"menu "File > Export as PDF…""#, "wait 300",
        #"write "Cursor" "Fix it" send"#, #"write "Notes" "Milk""#, "look", #"say "Hi.""#, #"ask "Which one?""#, #"done "Done.""#, #"point #3 "Here""#, "circle 1 2 3", "arrow 1 2 3 4", "clear",
        #"run "ls""#,
    ])
    func actionsAreWrittenAsTheyAreRead(_ line: String) throws {
        let action = try CommandParser.parse(line).get()
        #expect(try CommandParser.parse(action.line).get() == action)
        #expect(!action.doing(on: nil).isEmpty)
    }

    @Test func textWithNewLinesStaysOnOneLine() throws {
        let action = Action.type(control: 4, text: "one\ntwo\t\"three\" \\ four")
        #expect(!action.line.contains("\n"))
        #expect(try CommandParser.parse(action.line).get() == action)
    }

    @Test func stepsNameTheControl() {
        let screen = Snapshot(app: "Notes", window: "", controls: [.init(1, "button", "New Note"), .init(2, "text field", "")])
        #expect(Action.press(control: 1, .left).doing(on: screen) == "Pressing New Note")
        #expect(Action.type(control: 2, text: "secret").doing(on: screen) == "Typing in a text field", "Never what is typed")
        #expect(Action.press(control: 9, .left).doing(on: screen) == "Pressing a control")
        #expect(Action.press(control: 1, .left).did(on: screen) == "Pressed New Note in Notes", "History says which app")
        #expect(Action.open("Safari").did(on: screen) == "Opened Safari")
        #expect(Action.scroll(control: nil, .down, pixels: 500).doing(on: screen) == "Scrolling down")
        #expect(Action.scroll(control: nil, .up, pixels: 500).did(on: screen) == "Scrolled up in Notes")
    }

    @Test(arguments: [
        ("Text Ana that I'm running late", "Tell Ana on WhatsApp I'll be at the station at six", true),
        ("Add bread to my list", "Put oat milk and coffee on my shopping list", true),
        ("Turn on dark mode", "Switch to dark mode", true),
        ("Open Safari", "Open Notes", false), ("Tell Pedro hi", "Tell Ana I'm late", false), ("What's the weather?", "Tell Ana I'm late", false),
    ])
    func similarRequestsAreFound(_ request: String, _ other: String, _ isLike: Bool) { #expect((RequestKind.likeness(request, other) >= 2) == isLike) }

    @Test(arguments: [
        ("Click send", true), ("Could you open the second email?", true), ("Please reply to Ana", true), ("What does this page say?", true), ("Tell Ana I'm late", true),
        ("What's on my screen?", true), ("What did Mum say on WhatsApp?", true), ("Anything new in Slack?", true), ("What's the capital of Australia?", false), ("Tell me a joke", false), ("How are you?", false), ("What does entropy mean?", false),
        ("So scroll down slowly from top to bottom.", true), ("Um, open Safari", true), ("Right, what's the capital of Australia?", false),
    ])
    func onlySomeRequestsNeedTheScreen(_ request: String, _ needs: Bool) { #expect(RequestKind.needsScreen(request) == needs) }

    @Test(arguments: [
        ("What is on this page?", true), ("Read me the first step", true), ("Okay, so what are you seeing?", true), ("Is this page safe?", true),
        ("Tell me what it says", true), ("Summarise this", true), ("What does example.com say?", true), ("", true),
        ("Run button.", false), ("Okay, so set the location to Japan", false), ("Can you scroll down a little?", false), ("Go to the videos", false),
        ("What's the weather? And text Ana I'm late.", false), ("Read me the email.\nThen reply OK", false),
        ("Can you see the total?", true), ("Do you see a price?", true), ("Show me what's on this page", true), ("Check what this page says", true),
        ("Look at my photos", true), ("Should I buy this?", true), ("Hi, what's on this page?", true), ("Hmm, what is that?", true),
        ("So now you go to profiles", false), ("I want you to open up an anonymous tab", false), ("Tell Ana I'm late", false),
        ("Do it", false), ("Do it again.", false), ("Quit Safari", false), ("Publish the post", false), ("Do not send it", true), ("Don't send it to Ana", true),
        ("Like, what's on this page?", true), ("Update on my order?", true), ("Order status?", true), ("Find out who sent this", true),
        ("Do these numbers add up?", true), ("Tell us what it says", true), ("Try to figure out what it means", true), ("Let me know what it says", true),
        ("Message Ana that I'm late", false), ("Let Ana know I'm late", false), ("Ping Ana", false), ("Answer Ana", false), ("Tap the blue button", false),
        ("Hit send", false), ("Launch Safari", false), ("Yes, send it", false), ("Sure, reply to Ana", false), ("I'd like you to open Mail", false),
        ("Can you quickly open Mail", false), ("Read Ana's message and reply to her", false), ("Try again", false),
        ("Do all these prices include VAT?", true), ("do the numbers add up", true), ("Book recommendations on this page?", true), ("Search results for my name?", true),
        ("Close enough?", true), ("Go through this page and tell me what it says", true), ("Can you tell me what's on this page?", true),
        ("Could you send it to Ana?", false), ("Will you please quit Safari?", false), ("Is it done? Then publish it.", false),
    ])
    func onlyAskingGivesNoPermissionToAct(_ request: String, _ only: Bool) { #expect(RequestKind.onlyAsks(request) == only) }

    @Test(arguments: [
        ("I'll take a look at WhatsApp for you.", true), ("On it — Ana, coming right up.", true), ("Let me check.", true), ("Opening Mail now.", true),
        ("I’m going to find it.", true), ("Canberra. People often guess Sydney.", false), ("All good, thanks.", false), ("Mum asked about Sunday.", false),
        ("Scrolling slowly from the top", true), ("Sure, searching for it now.", true), ("I'm scrolling down.", true), ("Typing it in.", true),
        ("I'm doing great, thanks.", false), ("The site has a scrolling banner at the top.", false), ("That page is about cooking.", false),
        ("Reading before bed helps you sleep.", false), ("Setting small goals works best.", false), ("Try turning your router off and on.", false),
        ("A scrolling banner is annoying.", false), ("Your writing is lovely.", false),
    ])
    func promisesAreHeard(_ spoken: String, _ promises: Bool) { #expect(RequestKind.promises(spoken) == promises) }

    @Test func additionsAreRecognised() {
        #expect(RequestKind.addition("Also, close the window") == "close the window")
        #expect(RequestKind.addition("And then press send") == "press send")
        #expect(RequestKind.addition("Close the window") == nil)
        #expect(RequestKind.addition("Also") == nil)
    }

    @Test func limits() {
        var work = WorkLimits()
        for _ in 1..<WorkLimits.rounds { work.ended(nil, took: .seconds(1)) }
        #expect(!work.isReached && !work.needsSmart)
        work.ended(nil, took: .seconds(1))
        #expect(work.isReached)

        work = WorkLimits()
        work.ended(nil, took: WorkLimits.time)
        #expect(work.isReached)

        work = WorkLimits()
        for failure in ["a", "b", "a", "b"] { work.ended(failure, took: .zero) }
        #expect(!work.isReached && work.needsSmart)
        work.ended("a", took: .zero)
        #expect(work.isReached)
    }

    @Test func aBenchMayLiftTheLimitsWithoutChangingTheDefaults() {
        #expect(WorkLimits().allowedRounds == 25 && WorkLimits().allowedTime == .seconds(300))
        var lifted = WorkLimits(rounds: 60, time: .seconds(1_200))
        for _ in 1..<60 { lifted.ended(nil, took: .seconds(10)) }
        #expect(!lifted.isReached)
        lifted.ended(nil, took: .seconds(10))
        #expect(lifted.isReached)
        var failing = WorkLimits(rounds: 60)
        for _ in 0..<WorkLimits.sameFailure { failing.ended("a", took: .zero) }
        #expect(failing.isReached, "The same failure still ends it")
    }
}
