import Foundation
import Testing
@testable import SamanthaCore

private func fileData(_ id: String) throws -> Data {
    try Data(contentsOf: builtIn.appending(path: "\(id).json"))
}

private func edited(_ changes: [String: Any]) throws -> Data {
    var object = try #require(try JSONSerialization.jsonObject(with: fileData("samantha")) as? [String: Any])
    object.merge(changes) { _, new in new }
    return try JSONSerialization.data(withJSONObject: object)
}

@Suite struct ProfileTests {
    @Test(arguments: [
        ("samantha", "Hey Samantha", "af_aoede", ["Theodore"]),
        ("jarvis", "Hey Jarvis", "bm_lewis", ["Sir", "Tony"]),
        ("alfred", "Hey Alfred", "bm_george", ["Sir", "Master Wayne"]),
    ])
    func builtInProfilesLoad(id: String, wake: String, voice: String, callsYou: [String]) throws {
        let profile = try Profile.load(from: fileData(id))
        #expect(profile.id == id)
        #expect(profile.wakePhrase == wake)
        #expect(profile.voice == voice)
        #expect(profile.callsYou == callsYou)
    }

    @Test func rulesNoLongerBanInterruptWordsOrDenyBeingAnAI() throws {
        for id in ["samantha", "jarvis", "alfred"] {
            let rules = try Profile.load(from: fileData(id)).speakingRules.lowercased()
            #expect(!rules.contains("never say"))
            #expect(!rules.contains("never mention"))
        }
    }

    @Test(arguments: [("samantha", "she", "her", "her"), ("jarvis", "he", "him", "his")])
    func pronounsFollowTheVoice(id: String, subject: String, object: String, possessive: String) throws {
        let pronouns = try Profile.load(from: fileData(id)).pronouns
        #expect([pronouns.subject, pronouns.object, pronouns.possessive] == [subject, object, possessive])
    }

    @Test func survivesSavingAndLoading() throws {
        let profile = try Profile.load(from: fileData("jarvis"))
        #expect(try Profile.load(from: JSONEncoder().encode(profile)) == profile)
    }

    @Test func unknownFieldsAreIgnored() throws {
        let original = try Profile.load(from: fileData("samantha"))
        let data = try edited(["safety": "off", "apiKey": "x", "shortcut": "cmd+q"])
        #expect(try Profile.load(from: data) == original)
    }

    @Test func badFieldsAreRefused() throws {
        let cases: [(String, Any)] = [
            ("id", "../../evil"), ("id", ""), ("name", " "), ("name", "a\nb"),
            ("wakePhrase", ""), ("voice", "../voice"), ("sleepPhrases", [String](repeating: "bye", count: 41)),
            ("callsYou", [String(repeating: "x", count: 41)]),
            ("personality", String(repeating: "x", count: 2_001)),
            ("accentColor", "red"),
        ]
        for (field, value) in cases {
            #expect(throws: ProfileError.invalid(field: field)) {
                try Profile.load(from: edited([field: value]))
            }
        }
    }

    @Test func otherBadFilesAreRefused() throws {
        #expect(throws: ProfileError.unsupportedSchema(2)) { try Profile.load(from: edited(["schema": 2])) }
        #expect(throws: ProfileError.unreadable) { try Profile.load(from: Data("not json".utf8)) }
        #expect(throws: ProfileError.fileTooLarge) {
            try Profile.load(from: Data(count: Profile.maxFileBytes + 1))
        }
    }
}
