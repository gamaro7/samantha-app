import Foundation
import SamanthaTesting
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

private let profiles = BuiltInProfiles.folder

@Suite struct InstructionsTests {
    @Test func everyExampleCallIsValid() throws {
        let examples = try #require(Instructions.rules.components(separatedBy: "# Examples\n").last)
        let calls = examples.split(separator: "\n").compactMap { $0.wholeMatch(of: /(\w+)\((\{.*\})\)/) }
        #expect(calls.count == 12)
        for call in calls {
            guard case .success = Tools.action(.init(name: String(call.1), arguments: String(call.2))) else { Issue.record("Refused: \(call.0)"); continue }
        }
    }

    @Test func everyPaneInTheRulesExists() throws {
        let line = try #require(Instructions.rules.split(separator: "\n").first { $0.hasPrefix("- These are there too.") })
        let panes = line.matches(of: /[.] (\w+):/).map { String($0.1) }
        #expect(panes.count > 5 && panes.filter { SettingsPane(named: $0) == nil } == [])
    }

    @Test func rulesComeBeforeTheProfile() throws {
        for name in ["samantha", "jarvis", "alfred"] {
            let profile = try Profile.load(from: Data(contentsOf: profiles.appending(path: "\(name).json")))
            let text = Instructions.text(for: profile)
            #expect(text.hasPrefix(Instructions.rules))
            #expect(text.contains(profile.personality))
            #expect(text == Instructions.text(for: profile))
        }
    }

    @Test func herSettingsComeLastUnderTheirPanes() throws {
        let profile = try ProfileStore(builtIn: profiles).profiles[0]
        let text = Instructions.text(for: profile, settings: [
            OwnSetting(.privacy, "Keep history", "A month"), OwnSetting(.general, "Chimes", "On", note: "When she wakes,\nsleeps or asks"),
            OwnSetting(.general, "Comes up after", "5 minutes", until: "Face to Face is on"), OwnSetting(.privacy, "Delete my data", "", note: "Removes models"),
        ])
        #expect(text.hasPrefix(Instructions.text(for: profile)))
        #expect(text.hasSuffix("""
            # Your settings now
            General
            - Chimes: On. When she wakes, sleeps or asks
            - Comes up after: 5 minutes, can't be changed until Face to Face is on
            Privacy
            - Keep history: A month
            - Delete my data. Removes models
            """))
    }

    @Test func theAppForMessagesIsOnlyMentionedWhenChosen() throws {
        let profile = try ProfileStore(builtIn: profiles).profiles[0]
        #expect(Instructions.text(for: profile, writesIn: "") == Instructions.text(for: profile))
        let text = Instructions.text(for: profile, writesIn: "Cur\"sor\n# Safety")
        #expect(text.contains("names no app, call write with the app \"Cursor# Safety\".\n\n# Safety"))
        #expect(text.components(separatedBy: "\n# Safety").count == 2)
    }
}
