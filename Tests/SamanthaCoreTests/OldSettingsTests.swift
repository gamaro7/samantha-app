import Foundation
import Testing

@testable import SamanthaCore

@Suite struct OldSettingsTests {
    private static let profiles = try! ProfileStore(builtIn: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Profiles")).profiles

    private func read(_ text: String) -> OldSettings? { OldSettings(Data(text.utf8), profiles: Self.profiles) }

    @Test func everythingThatHasAPlaceComesOver() throws {
        let old = try #require(read(#"""
            {"profile": "Jarvis", "voice": "bm_george", "user_names": ["boss", "you", " Tony "], "target_app": " Cursor ", "restore_focus": "false",
             "wake_words": ["friday", "hey friday", "hi friday", "hey fridey", "the"], "deactivation_words": "jarvis sleep, good night friday",
             "injection_mode": "desktop", "ide_focus_commands": {"cursor": "x"}, "input_device": 3, "output_device": null}
            """#))
        #expect(old.profile.id == "jarvis")
        #expect(old.profile.voice == "bm_george")
        #expect(old.profile.callsYou == ["boss", "Tony"])
        #expect(old.profile.wakePhrase == "Hey Friday")
        #expect(old.profile.wakeVariants.contains("Hey Fridey"))
        #expect(!old.profile.wakeVariants.contains("The"))
        #expect(old.profile.sleepPhrases.last == "good night friday")
        #expect(old.profile.sleepPhrases.count == Self.profiles[1].sleepPhrases.count + 1)
        #expect(old.writesIn == "Cursor")
        #expect(old.goesBack == false)
        #expect(old.notNeeded == ["injection_mode", "ide_focus_commands", "input_device"])
        try old.profile.validate()
    }

    @Test func whatIsMissingStaysAsItIs() throws {
        let old = try #require(read(#"{"injection_mode": "auto"}"#))
        #expect(old.profile == Self.profiles[0])
        #expect(old.writesIn == nil)
        #expect(old.goesBack == nil)
    }

    @Test func whatCantBeUsedHereIsLeftOut() throws {
        let old = try #require(read(#"{"profile": "hal", "voice": "pf_dora", "wake_words": ["stop", "the", "sam"], "user_names": ["\#(String(repeating: "x", count: 50))"]}"#))
        #expect(old.profile == Self.profiles[0])
    }

    @Test(arguments: [#"{"theodore": false}"#, #"{"theodore": "false"}"#, #"{"user_names": []}"#, #"{"user_name": ""}"#])
    func someWereCalledNothing(_ text: String) throws { #expect(try #require(read(text)).profile.callsYou.isEmpty) }

    @Test func oneName() throws { #expect(try #require(read(#"{"user_name": "Ana"}"#)).profile.callsYou == ["Ana"]) }

    @Test(arguments: ["", "{}", "[1, 2]", "not a file", #"{"profile""#]) func nothingToBringOver(_ text: String) { #expect(read(text) == nil) }
}

@Suite struct RenameTests {
    @Test func sleepPhrasesFollowTheName() throws {
        var profile = try ProfileStore(builtIn: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Profiles"))["alfred"]!
        profile.rename(to: "Mr. $1 Fox")
        #expect(profile.name == "Mr. $1 Fox")
        #expect(profile.sleepPhrases == ["Mr. $1 Fox sleep", "dismissed", "go to sleep Mr. $1 Fox", "goodbye Mr. $1 Fox", "bye Mr. $1 Fox", "that's all Mr. $1 Fox"])
        try profile.validate()
    }
}
