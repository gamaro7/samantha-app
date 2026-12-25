import Foundation
import Testing
@testable import SamanthaCore

private let store = try! ProfileStore(builtIn: builtIn)
private let samantha = store["samantha"]!, jarvis = store["jarvis"]!, alfred = store["alfred"]!

@Suite struct WakePhraseTests {
    @Test func keepsWhatWasSaidAfterIt() {
        let wake = WakePhrase(samantha)
        #expect(wake.request(in: "Hey Samantha, scroll down.") == "scroll down.")
        #expect(wake.request(in: "hey samantha What's the time?") == "What's the time?")
        #expect(wake.request(in: "Hey, Samantha.") == "")
        #expect(wake.request(in: "Hey Samantha. Hey Samantha, stop.") == "stop.")
        #expect(wake.request(in: "I'll call you back. Hey Samantha, open Safari.") == "open Safari.")
    }

    @Test func otherMentionsDoNotWakeHer() {
        let wake = WakePhrase(samantha)
        for text in ["I spoke to Sam yesterday", "Samantha is here", "I said hey Samantha to her", "Hey Sam", "Hey", ""] {
            #expect(wake.request(in: text) == nil, "\(text)")
        }
        #expect(wake.request(in: "Hey Jarvis, stop") == nil)
    }

    @Test func splitAndMisspelledNamesCount() throws {
        var profile = alfred
        profile.wakeVariants = ["Hey Alford"]
        let wake = WakePhrase(profile)
        #expect(wake.request(in: "Hey Al Fred, open Mail") == "open Mail")
        #expect(wake.request(in: "Hey Alford, open Mail") == "open Mail")
        #expect(wake.withoutName("Alford, stop") == "stop")
    }

    @Test func aQuickHeyIsForgiven() {
        let wake = WakePhrase(jarvis)
        for text in ["K. Jarvis, stop", "Kjarvis, stop", "Tay Jarvis, stop", "Hey Jervis, stop", "Okay Jarbis, stop"] { #expect(wake.request(in: text) == "stop", "\(text)") }
        for text in ["The Jarvis files are here", "Say Jarvis three times", "Hey Harris", "Hey Travis", "Jarvis, stop"] { #expect(wake.request(in: text) == nil, "\(text)") }
    }

    private func invented(_ phrase: String, name: String) -> WakePhrase {
        var profile = jarvis
        (profile.name, profile.wakePhrase, profile.wakeVariants) = (name, phrase, [])
        return WakePhrase(profile)
    }

    @Test func aCallThatSoundsTheSameCounts() {
        let wake = invented("Hey Tobias", name: "Tobias")
        for text in ["Ei Tobias, open Mail", "Hei, Tobias, open Mail", "Hej Tobias. Open Mail", "Ehi Tobías, open Mail", "Hey Toubias, open Mail", "Hey Tovias open Mail"] {
            #expect(wake.request(in: text)?.lowercased() == "open mail", "\(text)")
        }
    }

    @Test func aGreetingOneSoundOffCountsWhenAPauseFollowsTheName() {
        let wake = invented("Hey Tobias", name: "Tobias")
        for text in ["Rei Tobias, open Mail", "Pay Tobias. Open Mail", "Et Tobias"] { #expect(wake.request(in: text) != nil, "\(text)") }
        for text in ["Rei Tobias open Mail", "Pay Tobias back", "Oh Tobias is here", "Hello Tobias, open Mail"] { #expect(wake.request(in: text) == nil, "\(text)") }
    }

    @Test func aSentenceCutOffMidwayIsNotAPause() {
        let wake = invented("Hey Tobias", name: "Tobias")
        #expect(wake.request(in: "Rei Tobias.", isUnfinished: true) == nil)
        #expect(wake.request(in: "So Tobias", isUnfinished: true) == nil)
        #expect(wake.request(in: "Rei Tobias, open", isUnfinished: true) == "open")
        #expect(wake.request(in: "Hey Tobias", isUnfinished: true) == "")
    }

    @Test func aPhraseWithoutAGreetingIsHeardBySoundOnItsOwn() {
        let wake = invented("Computer", name: "Edwin")
        #expect(wake.request(in: "Komputer, open Mail") == "open Mail")
        for text in ["Edwin, open Mail", "Commuter, open Mail", "Komputer science is hard"] { #expect(wake.request(in: text) == nil, "\(text)") }
    }

    @Test func anotherNameNeverPassesAsAGreetingAndTheName() {
        #expect(WakePhrase(alfred).request(in: "Hi Wilfred, how are you?") == nil)
        #expect(invented("Hey Tobias", name: "Tobias").request(in: "Hi Estobias, how are you?") == nil)
    }

    @Test func soundingAlikeStillNeedsTheGreetingAtTheStart() {
        let wake = invented("Hey Tobias", name: "Tobias")
        for text in ["Tobias, open Mail", "Tobias is here", "I said hey Tobias to her", "Hey Toby", "Hey Tamsin", "Obias", "So Tobias called me back"] {
            #expect(wake.request(in: text) == nil, "\(text)")
        }
    }

    @Test func aPhraseInsideASentenceIsQuoted() {
        let wake = invented("Hey Tobias", name: "Tobias")
        for text in ["I said hey Tobias to her", "And then I said, hey Tobias, how are you?", "It rained. He shouted rei Tobias, wait", "He shouted, Hey Toby"] {
            #expect(wake.isQuoted(in: text), "\(text)")
        }
        for text in ["It rained all day. Hey Tobias, open Mail", "Hey Tobias. I said hey Tobias", "It rained all day. Hey Toby", "It rained all day", "Tobias is here", ""] {
            #expect(!wake.isQuoted(in: text), "\(text)")
        }
    }

    @Test func nameIsTakenOffEitherEnd() {
        let wake = WakePhrase(samantha)
        #expect(wake.withoutName("Samantha, stop.") == "stop.")
        #expect(wake.withoutName("Stop, Samantha!") == "Stop")
        #expect(wake.withoutName("Tell Samantha to stop") == "Tell Samantha to stop")
    }
}

@Suite struct SpokenControlTests {
    private func parse(_ text: String, _ active: Profile = samantha) -> SpokenControl? {
        SpokenControl.parse(text, active: active, all: store.profiles)
    }

    @Test func understandsControls() {
        #expect(parse("Stop.") == .stop)
        #expect(parse("Samantha, stop!") == .stop)
        #expect(parse("Please be quiet, Samantha") == .stop)
        #expect(parse("Skip that.") == .skip)
        #expect(parse("Continue, please.") == .carryOn && parse("Proceed.") == .carryOn)
        #expect(parse("Switch to Jarvis.") == .switchTo("jarvis"))
        #expect(parse("Switch to Javis.") == .switchTo("jarvis"))
        #expect(parse("Can I talk to Alfred, please?") == .switchTo("alfred"))
    }

    @Test func aPoliteRequestIsTheSameControl() {
        for ask in ["Can you", "Could you please", "Would you", "Will you just", "May you", "Samantha, can you", "Now, could you", "Please, can you"] {
            for (words, control) in [("stop", SpokenControl.stop), ("skip that", .skip), ("carry on", .carryOn), ("switch to Jarvis", .switchTo("jarvis")), ("go to sleep", .sleep),
                                     ("show yourself", .face(.show)), ("show my screen", .face(.hide)), ("go away", .face(.goAway))] {
                for end in ["?", ", please?", " now?", " for me?"] { #expect(parse("\(ask) \(words)\(end)") == control, "\(ask) \(words)\(end)") }
            }
        }
        #expect(parse("Could you stop for me now, please, Samantha?") == .stop && parse("Bye now, Samantha.") == .sleep)
        for phrase in ["Can you sleep?", "Can you?", "Could you stop the music?", "Can I stop?", "Can you show yourself to Grandma?", "Would you", "May you"] { #expect(parse(phrase) == nil, "\(phrase)") }
    }

    @Test func aWindowTheUserAsksToSeeStaysUpAfterTheJob() {
        for said in ["Show me my calendar", "Samantha, open Safari", "Play the video", "Let me see my photos", "Can you bring up my notes?"] { #expect(FaceWish.asksToSee(said), "\(said)") }
        for said in ["What time is it?", "Reply to Amy that I'm late", "Turn the volume down", "How many showers are due today?"] { #expect(!FaceWish.asksToSee(said), "\(said)") }
    }

    @Test func faceToFaceIsAskedForInPlainWords() {
        for phrase in ["Show yourself.", "Samantha, show yourself!", "Show yourself, please.", "Face to face.", "Face-to-face", "Let me see you.", "Show me your face.", "Can you go face to face?", "Show your self."] { #expect(parse(phrase) == .face(.show), "\(phrase)") }
        for phrase in ["Show my screen.", "Show me my screen", "Hide.", "Hide yourself, Samantha."] { #expect(parse(phrase) == .face(.hide), "\(phrase)") }
        for phrase in ["Stop showing it.", "Stop showing me that", "Hide the window, please."] { #expect(parse(phrase) == .face(.justHer), "\(phrase)") }
        #expect(parse("Go away.") == .face(.goAway) && parse("Go away, Samantha!") == .face(.goAway))
    }

    @Test func askingToSeeSomethingElseIsNotFaceToFace() {
        for phrase in [
            "Show me my calendar", "Show my screen time", "Show yourself out", "Hide the Dock", "Hide this app", "Stop showing notifications", "Go away message",
            "Book a face to face meeting", "Let me see your work", "Show the screen saver", "Tell them to go away",
        ] { #expect(parse(phrase) == nil, "\(phrase)") }
    }

    @Test func sleepPhrasesBelongToTheProfile() {
        for phrase in ["Samantha sleep", "Samantha, sleep.", "Go to sleep, Samantha", "That's all, Samantha."] { #expect(parse(phrase) == .sleep) }
        #expect(parse("Stand by.", jarvis) == .sleep)
        #expect(parse("Dismissed.", alfred) == .sleep)
        #expect(parse("Dismissed.", samantha) == nil)
    }

    @Test func goodbyesMayStartWithThanks() {
        for phrase in ["Thanks, bye Samantha.", "Okay, goodbye Samantha", "Thank you Samantha, bye.", "Alright, that's all, Samantha.", "Good night, Samantha.", "Bye bye Samantha!"] {
            #expect(parse(phrase) == .sleep, "\(phrase)")
        }
        for phrase in ["Tell Amy goodbye Samantha", "Write bye in the chat", "Say good night to the kids"] { #expect(parse(phrase) == nil, "\(phrase)") }
    }

    @Test func goodbyesComeInManyForms() {
        for phrase in ["Bye for now.", "Alright, that's all for now.", "Okay Samantha, see you.", "See you later!", "Goodbye, thank you.", "Night, Samantha.", "by Samantha", "Hey Samantha, bye."] {
            #expect(parse(phrase) == .sleep, "\(phrase)")
        }
        for phrase in ["Good night, Javis.", "by Jarvis.", "Bye-bye, Jabis."] { #expect(parse(phrase, jarvis) == .sleep, "\(phrase)") }
        for phrase in ["That's it.", "Later.", "I'm done.", "Thank you.", "Night.", "By the way, what's the weather?", "Tell Amy I said bye.", "Buy milk.", "See you at eight"] {
            #expect(parse(phrase) == nil, "\(phrase)")
        }
    }

    @Test func leavesOtherSentencesAlone() {
        for text in ["Stop the music and open Mail", "Switch to Safari", "How do I sleep better?", "Skip to the next song", ""] {
            #expect(parse(text) == nil, "\(text)")
        }
    }
}

@Suite struct SilenceTests {
    @Test func cutsTheSilenceBeforeTheFirstSound() {
        let speech = [Float](repeating: 0.001, count: 1_000) + [0.3, -0.2, 0.001]
        #expect(Silence.lead(speech) == 1_000)
        #expect(Silence.trimmingLead(speech, keep: 100) == [Float](repeating: 0.001, count: 100) + [0.3, -0.2, 0.001])
        #expect(Silence.trimmingLead([0.3, 0], keep: 100) == [0.3, 0])
        #expect(Silence.trimmingLead([0, 0.001], keep: 100).isEmpty)
    }

    @Test func aMicrophoneIsSilentOnlyAfterNothingButEmptySamples() {
        var watch = SilenceWatch(limit: 1_000)
        let empty = [Float](repeating: 0, count: 500), quiet = [Float](repeating: 0, count: 499) + [0.000_001]
        #expect(!watch.changes(with: empty) && !watch.isSilent)
        #expect(!watch.changes(with: quiet) && !watch.isSilent)
        #expect(!watch.changes(with: empty) && !watch.isSilent)
        #expect(watch.changes(with: empty) && watch.isSilent)
        #expect(!watch.changes(with: empty) && watch.isSilent)
        #expect(watch.changes(with: quiet) && !watch.isSilent)
        #expect(!watch.changes(with: quiet) && !watch.isSilent)
    }
}

@Suite struct InstantCommandTests {
    @Test(arguments: [
        ("Scroll down.", .scroll(.down, .normal)),
        ("Scroll down a bit.", .scroll(.down, .little)),
        ("Scroll a little up", .scroll(.up, .little)),
        ("Scroll to the top of the page.", .scroll(.up, .end)),
        ("Scroll all the way down", .scroll(.down, .end)),
        ("Go to the bottom", .scroll(.down, .end)),
        ("Page down", .scroll(.down, .lot)),
        ("Scroll to the right", .scroll(.right, .normal)),
        ("Openwikipedia.org.", .open("wikipedia.org")),
        ("But notes on the left.", .arrange(app: "notes", .left)),
        ("Click 12.", .click(.number(12), .left)),
        ("Click number twenty three", .click(.number(23), .left)),
        ("Double-click five", .click(.number(5), .double)),
        ("Right click on Budget", .click(.label("Budget"), .right)),
        ("Click on the Sign in button.", .click(.label("Sign in"), .left)),
        ("Click Terms and conditions", .click(.label("Terms and conditions"), .left)),
        ("Click ask first.", .click(.label("ask first"), .left)),
        ("Click delete all 300 rows", .click(.label("delete all 300 rows"), .left)),
        ("Click.", .click(.pointer, .left)), ("Click here.", .click(.pointer, .left)), ("Click this.", .click(.pointer, .left)), ("Can you click on this one, please?", .click(.pointer, .left)),
        ("Double-click this", .click(.pointer, .double)), ("Right click right here", .click(.pointer, .right)),
        ("Can you please scroll down?", .scroll(.down, .normal)), ("May you scroll down for me, please?", .scroll(.down, .normal)), ("Will you just scroll down now?", .scroll(.down, .normal)),
        ("Press Enter.", .key(KeyCombo([], "return"), times: 1)),
        ("Press Command Shift T", .key(KeyCombo([.cmd, .shift], "t"), times: 1)),
        ("Press Command+1", .key(KeyCombo([.cmd], "1"), times: 1)),
        ("Press the down arrow three times", .key(KeyCombo([], "down"), times: 3)),
        ("Press Submit", .click(.label("Submit"), .left)),
        ("New tab", .key(KeyCombo([.cmd], "t"), times: 1)),
        ("Go back.", .key(KeyCombo([.cmd], "["), times: 1)),
        ("Zoom in", .key(KeyCombo([.cmd], "+"), times: 1)),
        ("Undo that", .key(KeyCombo([.cmd], "z"), times: 1)),
        ("Find invoice on this page", .find("invoice")),
        ("Open Safari.", .open("Safari")),
        ("Open the Downloads folder", .open("Downloads")),
        ("Open settings", .open("settings")),
        ("Open your settings", .settings(nil)),
        ("Open your privacy settings.", .settings(.privacy)),
        ("Open Samantha's AI settings", .settings(.ai)),
        ("Open github.com", .open("github.com")),
        ("Go to example dot org", .open("example.org")),
        ("Switch to Visual Studio Code", .switchTo(app: "Visual Studio Code")),
        ("Move the window to the left", .arrange(app: nil, .left)),
        ("Put Notes on the right", .arrange(app: "Notes", .right)),
        ("Make it full screen", .fullScreen(isFilm: false)),
        ("Put it in full screen", .fullScreen(isFilm: false)),
        ("Full screen.", .fullScreen(isFilm: false)),
        ("Maximize the window", .arrange(app: nil, .full)),
        ("Put Safari in full screen", .arrange(app: "Safari", .full)),
        ("Put the video in full screen", .fullScreen(isFilm: true)),
        ("Make the film full screen", .fullScreen(isFilm: true)),
        ("Now leave full screen", .arrange(app: nil, .windowed)),
        ("Exit full screen.", .arrange(app: nil, .windowed)),
        ("Window left", .arrange(app: nil, .left)),
        ("Minimize Safari", .arrange(app: "Safari", .minimize)),
        ("Show numbers", .showNumbers),
        ("Again", .again),
        ("A little more", .more(.little)),
    ] as [(String, InstantCommand)])
    func understands(text: String, command: InstantCommand) { #expect(InstantCommand.parse(text) == command) }

    @Test(arguments: [
        ("cmd++", 1, [
            "Zoom in.", "Zoom in a bit", "Zoom in a little more", "Can you zoom in on this page?", "Zoom in on the page, please", "Zoom the page in", "Zoom in here", "Zoom in more", "Zoom in again",
            "Make the page bigger", "Make this website a bit larger", "Um, zoom in",
        ]),
        ("cmd++", 2, ["Zoom in twice", "Zoom in on the page two times"]), ("cmd++", 3, ["Zoom in a lot", "Zoom in three times", "Zoom way in", "Zoom in on this page a lot", "Make the page a lot bigger"]),
        ("cmd+-", 1, ["Zoom out.", "Zoom out a little", "Zoom out of this page", "Zoom this page out", "Make the page smaller"]), ("cmd+-", 4, ["Zoom out 4 times"]),
        ("cmd+0", 1, [
            "Reset zoom", "Reset the zoom.", "Reset the zoom level", "Could you reset the page zoom?", "Reset the zoom on this page", "Zoom reset", "Undo the zoom", "Actual size",
            "Back to normal size", "Normal zoom", "Zoom back to normal", "Zoom to 100%", "Set the zoom to 100 percent", "Zoom to one hundred percent", "Make the page normal size",
        ]),
    ])
    func zoomIsUnderstoodInManyWords(key: String, times: Int, texts: [String]) {
        for text in texts { #expect(InstantCommand.parse(text) == .key(KeyCombo(key)!, times: times), "\(text)") }
    }

    @Test func dictationKeepsExactWords() {
        #expect(InstantCommand.parse("Type hello there, and then press enter.") == .type("hello there, and then press enter"))
        #expect(InstantCommand.parse("Type Is it ready?") == .type("Is it ready?"))
        #expect(InstantCommand.parse("Type Hi Dana. I'm late.") == .type("Hi Dana. I'm late."))
    }

    @Test(arguments: [
        "Open Safari and search for flights to Vienna", "Tell Grok to send the report and then run the tests",
        "Find a good restaurant", "Click the first result", "Open the latest invoice", "Go to the next page", "What's the time?",
        "Copy the table into Numbers", "Write to Dana that I'm late", "Scroll until you find the price", "Go up", "Make it left", "Number", "",
        "Close the window", "Select the second paragraph", "Move the meeting to the afternoon", "Click that one", "Click that", "Click it", "Click this button", "Press this", "Select this one", "Click on a link",
        "Click any button", "Press the last one", "Zoom in on the map", "Zoom in on the photo a bit", "Zoom to 150%", "Zoom in thirty times", "Zoom", "Normal size", "Zoom the map in",
        "Open Zoom and join the meeting", "Make the text bigger", "Make it bigger", "Reset", "Zoom in and find the total",
        "Put your pill at the bottom right", "Move the photo of the beach to the left", "Put the second picture from the top on the right",
    ])
    func everythingElseGoesToTheAI(text: String) { #expect(InstantCommand.parse(text)?.resolved(after: nil) == nil) }

    @Test func onlyAWholeOrderCoversOrLocksAtOnce() {
        let covers = ["Cover the screen", "Please cover my screens.", "Can you cover the display now?", "Okay, cover this Mac", "Hide the screen, please", "Activate cover", "Turn the cover on"]
        let locks = ["Lock the Mac", "Lock this Mac.", "Lock screen", "Please lock my computer", "Could you lock the screen for me?", "So lock the Mac", "Activate the lock, please"]
        let others = [
            "Cover", "Cover letter", "Turn the cover off", "Uncover the screen", "Cover the screen recording button", "Cover the screen, I'm off", "Lock", "Lock it", "Unlock the Mac", "Lock the note", "Lock the screen rotation", "Lock the Mac in ten minutes",
            "Look at the screen", "Look the screen", "Block the screen", "Clock the Mac", "Over the screen", "Lock the Mac and open Safari", "Don't lock the Mac", "How do I lock the Mac?", "Tell Amy to lock the Mac", "I need to leave",
        ]
        for text in covers { #expect(InstantCommand.parse(text) == .cover, "\(text)") }
        for text in locks { #expect(InstantCommand.parse(text) == .lock, "\(text)") }
        for text in others { #expect(![.cover, .lock].contains(InstantCommand.parse(text)), "\(text)") }
        #expect(InstantCommand.parse("Type lock the Mac") == .type("lock the Mac"))
        for command in [InstantCommand.cover, .lock] { #expect(!command.isWhole && command.repeatable(after: .again) == .again, "“Lock the screen” may go on with “rotation”, and “again” never locks") }
    }

    @Test func sayingPlainlyThatYouLeaveIsACommand() {
        let leaving = [
            "I'm leaving", "I’m leaving now.", "I am leaving right now", "Okay, I'm heading out", "I'm going out now", "So I'm stepping out", "I am stepping away", "I'm off", "I need to leave",
            "Okay, I have to go", "I gotta run", "I need to head out now", "Well, I have to leave",
            "Leaving", "Okay, heading out now", "Going out", "Stepping out", "Stepping away now", "Gotta go", "Gotta run now", "I've got to go", "I’ve got to head out",
        ]
        let others = [
            "I'm leaving the meeting", "I'm going out of my mind with this file", "I'm off the phone", "I'm off, see you tomorrow", "I'm leaving, but don't cover the screen", "I have to go to the next page", "I need to run the tests",
            "I need to leave a note", "I have to head out at six", "I'm not leaving", "She's leaving", "You're leaving", "Are you leaving?", "Should I leave?", "I'm leaving and open Safari", "Leaving the meeting", "Who is leaving", "Off", "Gotta", "Leave", "Go", "I need to", "I'm",
            "I'm living", "I'm reading out", "Reading out", "Living", "I need to live", "I have to do",
        ]
        for text in leaving { #expect(InstantCommand.parse(text) == .leaving, "\(text)") }
        for text in others { #expect(InstantCommand.parse(text) != .leaving, "\(text)") }
        #expect(!InstantCommand.leaving.isWhole && InstantCommand.leaving.repeatable(after: .again) == .again, "“I'm leaving” may go on with “the meeting”")
        #expect(InstantCommand.parse("Okay, have it") == InstantCommand.parse("Okay, save it"), "Words of a farewell change no near miss")
    }

    @Test func leavingAndSendingHerToSleepStayApart() {
        func control(_ text: String) -> SpokenControl? { SpokenControl.parse(text, active: samantha, all: store.profiles) }
        for text in ["I'm leaving", "Leaving", "I'm off", "I have to go", "Gotta go", "I gotta run now"] { #expect(control(text) == nil, "\(text)") }
        for text in ["Bye", "Goodbye Samantha", "Go to sleep", "See you later", "Go away"] {
            #expect(control(text) != nil && InstantCommand.parse(text) == nil, "\(text)")
        }
    }

    @Test func nearMissesCountOnlyForClosedCommands() {
        #expect(InstantCommand.parse("Page downs.") == .scroll(.down, .lot))
        #expect(InstantCommand.parse("Um, click twelve.") == .click(.number(12), .left))
        #expect(InstantCommand.parse("Click number fives.") == .click(.number(5), .left))
        #expect(InstantCommand.parse("So scrolls down a bit") == .scroll(.down, .little))
        for text in ["I opened Safari", "So what's new", "Okay", "I typed hello", "The window is open"] { #expect(InstantCommand.parse(text) == nil, "\(text)") }
    }

    @Test func numbers() {
        #expect(Words.number(["a", "hundred", "and", "five"]) == 105)
        #expect(Words.number(["one", "hundred", "twenty"]) == 120)
        #expect(Words.number(["ninety", "nine"]) == 99)
        #expect(Words.number(["seven"]) == 7)
        for bad in [["three", "twenty"], ["two", "three"], ["a"], ["fish"], ["-4"]] { #expect(Words.number(bad) == nil, "\(bad)") }
    }
}

@Suite struct LiveTextTests {
    @Test func wordsSettleWhenTwoPassesAgree() {
        var live = LiveText()
        live.add("Search for")
        #expect(live.settled == [] && live.changing == ["Search", "for"])
        live.add("Search for trains")
        #expect(live.settled == ["Search", "for"] && live.changing == ["trains"])
        live.add("Search for trains, to Flo")
        #expect(live.settled == ["Search", "for", "trains,"] && live.changing == ["to", "Flo"])
        live.add("Search for trains to Florence")
        #expect(live.text == "Search for trains, to Florence")
    }

    @Test func settledWordsNeverChange() {
        var live = LiveText()
        for pass in ["one two three", "one two three four", "won too three four five", "one"] { live.add(pass) }
        #expect(live.settled.starts(with: ["one", "two", "three"]))
    }

    @Test func wordsCanBeTakenOffTheFront() {
        var live = LiveText()
        for pass in ["Hey Samantha scroll", "Hey Samantha scroll down"] { live.add(pass) }
        #expect(live.dropping(2).text == "scroll down")
        #expect(live.dropping(2).settled == ["scroll"])
        #expect(live.dropping(9).isEmpty)
    }

    @Test(arguments: [
        ("Done.", "Done"), ("Sent. She knows.", "Sent. She knows"), ("Send it?", "Send it?"), ("Wait...", "Wait..."), ("Opening…", "Opening…"),
        ("It starts at 9 a.m.", "It starts at 9 a.m."), ("Version 1.2.", "Version 1.2"), ("Say “go on.”", "Say “go on.”"), ("", ""),
    ])
    func onlyTheDotThatEndsALineIsLeftOut(_ line: String, _ shown: String) {
        #expect(LiveText(final: line).withoutLastDot().text == shown)
        #expect(LiveText(settled: [], changing: LiveText(final: line).settled).withoutLastDot().text == shown)
    }
}

@Suite struct ShortcutGestureTests {
    private let start = ContinuousClock.now
    private func at(_ milliseconds: Int) -> ContinuousClock.Instant { start + .milliseconds(milliseconds) }

    @Test func aTapTypesWhileMuted() {
        #expect(ShortcutGesture.Meaning.talk.whenMuted(true) == .type)
        #expect(ShortcutGesture.Meaning.talk.whenMuted(false) == .talk)
        #expect(ShortcutGesture.Meaning.type.whenMuted(false) == .type)
        #expect(ShortcutGesture.Meaning.finish.whenMuted(true) == .finish)
    }

    @Test func tapHoldAndDoubleTap() {
        var gesture = ShortcutGesture()
        #expect(gesture.press(at: at(0)) == .talk)
        #expect(gesture.press(at: at(50)) == nil)
        #expect(gesture.release(at: at(100)) == nil)
        #expect(gesture.press(at: at(1_000)) == .talk)
        #expect(gesture.release(at: at(2_000)) == .finish)
        #expect(gesture.press(at: at(2_100)) == .talk)
        #expect(gesture.release(at: at(2_200)) == nil)
        #expect(gesture.press(at: at(2_400)) == .type)
        #expect(gesture.release(at: at(2_500)) == nil)
        #expect(gesture.press(at: at(2_600)) == .talk)
    }
}
