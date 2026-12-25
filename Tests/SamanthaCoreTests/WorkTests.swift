import Foundation
import Testing
@testable import SamanthaCore

@Suite struct WorkTests {
    @Test(arguments: [
        "press #7", "click 300 200", "click 300 200 right", "click 300 200 double", #"type #4 "Hello, \"you\" > a/b""#, "key cmd+shift+t", "scroll down 400", "scroll #3 up 200",
        "drag 1 2 3 4", "hover #9", #"select #2 "Two""#, "slide #4 to 61%", "slide #4 to 61.4%", "read #5", "copy", "paste", #"open "Safari""#, #"menu "File > Export as PDF…""#, "wait 300",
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
        let player = Snapshot(app: "Music", window: "", controls: [.init(1, "slider", "Volume"), .init(2, "slider", "")])
        #expect(Action.slide(control: 1, percent: 61).doing(on: player) == "Setting Volume to 61%")
        #expect(Action.slide(control: 2, percent: 5).did(on: player) == "Set a slider to 5% in Music")
        #expect(Action.slide(control: 1, percent: 40.9).doing(on: player) == "Setting Volume to 40.9%")
        #expect([61, 61.44, 61.46, 0.5, 100].map(Action.percent) == ["61%", "61.4%", "61.5%", "0.5%", "100%"], "One decimal at most, the same everywhere")
    }

    @Test(arguments: [
        ("Text Amy that I'm running late", "Tell Amy on WhatsApp I'll be at the station at six", true),
        ("Add bread to my list", "Put oat milk and coffee on my shopping list", true),
        ("Turn on dark mode", "Switch to dark mode", true),
        ("Open Safari", "Open Notes", false), ("Tell Pedro hi", "Tell Amy I'm late", false), ("What's the weather?", "Tell Amy I'm late", false),
        ("That was a good one", "Find a good song on Spotify", false), ("I don't like you", "Play a song I'd like", false),
        ("You want to be with him?", "I want the news every morning", false), ("It's cool, right?", "Put the cool one on the right", false),
        ("Good morning", "When I say good morning, open the news", true), ("I love you", "I love you", true),
    ])
    func similarRequestsAreFound(_ request: String, _ other: String, _ isLike: Bool) { #expect((RequestKind.likeness(request, other) >= 2) == isLike) }

    @Test(arguments: [
        ("Click send", true), ("Could you open the second email?", true), ("Please reply to Amy", true), ("What does this page say?", true), ("Tell Amy I'm late", true),
        ("What's on my screen?", true), ("What did Mum say on WhatsApp?", true), ("Anything new in Slack?", true), ("What's the capital of Australia?", false), ("Tell me a joke", false), ("How are you?", false), ("What does entropy mean?", false),
        ("So scroll down slowly from top to bottom.", true), ("Um, open Safari", true), ("Right, what's the capital of Australia?", false),
        ("Could you bring the sound up?", true), ("Mute the video", true), ("Lower the brightness", true),
        ("Samantha, turn the volume up", true), ("On YouTube, skip to 7:30", true), ("Amy, how are you?", false),
        ("Seek to 1:30", true), ("Slide the volume to half", true), ("Rewind it a bit", true),
    ])
    func onlySomeRequestsNeedTheScreen(_ request: String, _ needs: Bool) { #expect(RequestKind.needsScreen(request) == needs) }

    @Test(arguments: [
        ("What is on this page?", true), ("Read me the first step?", true), ("Okay, so what are you seeing?", true), ("Is this page safe?", true),
        ("Tell me what it says?", true), ("Summarise this?", true), ("What does example.com say?", true), ("", true),
        ("Run button.", false), ("Okay, so set the location to Japan", false), ("Can you scroll down a little?", false), ("Go to the videos", false),
        ("What's the weather? And text Amy I'm late.", false), ("Read me the email.\nThen reply OK", false),
        ("Can you see the total?", true), ("Do you see a price?", true), ("Show me what's on this page?", true), ("Check what this page says?", true),
        ("Look at my photos?", true), ("Should I buy this?", true), ("Hi, what's on this page?", true), ("Hmm, what is that?", true),
        ("So now you go to profiles", false), ("I want you to open up an anonymous tab", false), ("Tell Amy I'm late", false),
        ("Do it", false), ("Do it again.", false), ("Quit Safari", false), ("Publish the post", false), ("Do not send it?", true), ("Don't send it to Amy?", true),
        ("Like, what's on this page?", true), ("Update on my order?", true), ("Order status?", true), ("Find out who sent this?", true),
        ("Do these numbers add up?", true), ("Tell us what it says?", true), ("Try to figure out what it means?", true), ("Let me know what it says?", true),
        ("Message Amy that I'm late", false), ("Let Amy know I'm late", false), ("Ping Amy", false), ("Answer Amy", false), ("Tap the blue button", false),
        ("Hit send", false), ("Launch Safari", false), ("Yes, send it", false), ("Sure, reply to Amy", false), ("I'd like you to open Mail", false),
        ("Can you quickly open Mail", false), ("Read Amy's message and reply to her", false), ("Try again", false),
        ("Do all these prices include VAT?", true), ("do the numbers add up?", true), ("Book recommendations on this page?", true), ("Search results for my name?", true),
        ("Close enough?", true), ("Go through this page and tell me what it says?", true), ("Can you tell me what's on this page?", true),
        ("Could you send it to Amy?", false), ("Will you please quit Safari?", false), ("May you close this window?", false), ("May I close this window?", true), ("Is it done? Then publish it.", false),
        ("Can you bring the volume up a bit?", false), ("Could you lower the music?", false), ("Can you mute the video?", false), ("Raise the volume", false),
        ("Could you increase the brightness?", false), ("Can you decrease it a little?", false), ("Unmute it", false), ("Can you reduce the noise?", false),
        ("In Tunes, play Blue Coast from my Road Trip playlist", false), ("In Spotify, play some jazz", false), ("On YouTube, skip to 7:30", false),
        ("Okay, open Safari", false), ("Samantha, turn the volume up", false), ("Amy, could you send it?", false), ("In Mail, archive it and then reply", false),
        ("In Spotify, what's playing?", true), ("Amy, are you there?", true), ("Samantha, what time is it?", true), ("On YouTube, is it paused?", true),
        ("Tell me, what does it say?", true), ("Should I, um, close it?", true), ("Is it okay if I, you know, quit Safari?", true), ("Do I, uh, close this window?", true),
        ("how do I, um, set an alarm?", true), ("What does it mean, set as default?", true), ("Which one is it, play or pause?", true),
        ("Can I, uh, delete it?", true), ("So, how do I, um, quit it?", true), ("Do it, then close Safari", false), ("Okay, so, close Safari", false),
        ("Shouldn't I, uh, quit Safari first?", true), ("Can't I, uh, close it later?", true), ("What's the difference, archive or delete?", true),
        ("What's this, close it?", true), ("Who's that, block them?", true), ("Doesn't it, like, quit the app?", true), ("Quick question, quit Safari or keep it?", true),
        ("I wonder, close it or keep it?", true), ("Not sure, close it or not?", true), ("Any idea, um, close it or not?", true),
        ("Honestly, no idea, close it or not?", true), ("If I, uh, quit Safari, what happens?", true), ("If I, uh, close it, will I lose my work?", true),
        ("If it's spam, delete it?", true), ("What, close it?", true), ("Wait, what, close it?", true), ("Hmm, why, quit Safari?", true), ("Why, close it or not?", true),
        ("In your opinion, quit Safari or keep it?", true), ("In your view, close it or not?", true), ("In general, close it or keep it?", true),
        ("At this point, close it or not?", true), ("In theory, delete it or archive it?", true), ("On balance, quit or restart?", true),
        ("Seek to 1:30", false), ("Slide the volume to half", false), ("Jump to 2:00", false), ("Rewind to the start", false), ("Scrub to the middle", false),
        ("Can you, um, turn the volume up?", false), ("Could you, please, open Safari?", false), ("If it's spam, can you delete it?", true),
        ("Samantha, can you turn the volume up?", false), ("In Spotify, can you play some jazz?", false), ("Hypothetically, would you quit Safari?", true),
        ("If I asked, would you close this window?", true), ("In theory, could you quit Safari?", true), ("What do you think, would you close it?", true),
        ("Hypothetically, quit Safari?", true),
        ("Uh no Neve, I want you to play the song number 12 from the very beginning.", false), ("I'd like the next song.", false), ("Next song.", false),
        ("Volume to 50%.", false), ("Let's hear the next one.", false), ("That's not it.", false), ("Uh you opened up safari.", false), ("Okay.", true),
        ("Okay. What's on this page?", true), ("No, the other one", false), ("Order a pizza", false), ("Explain this page?", true),
        ("Should I, um, close it", false), ("If it's spam, delete it", false), ("Read me the first step", false), ("Uh Alfred, can you open up Brave Browser?", false), ("Can you uh say hi to Pimi?", false),
    ])
    func onlyAskingGivesNoPermissionToAct(_ request: String, _ only: Bool) { #expect(RequestKind.onlyAsks(request) == only) }

    @Test(arguments: [
        ("I'll take a look at WhatsApp for you.", true), ("On it — Amy, coming right up.", true), ("Let me check.", true), ("Opening Mail now.", true),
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
        #expect(!work.isReached && !work.needsThinking)
        work.ended(nil, took: .seconds(1))
        #expect(work.isReached)

        work = WorkLimits()
        work.ended(nil, took: WorkLimits.time)
        #expect(work.isReached)

        work = WorkLimits()
        for failure in ["a", "b", "a", "b"] { work.ended(failure, took: .zero) }
        #expect(!work.isReached && work.needsThinking)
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
