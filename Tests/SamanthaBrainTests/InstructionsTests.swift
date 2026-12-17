import Foundation
import Testing
@testable import SamanthaBrain
@testable import SamanthaCore

@Suite struct InstructionsTests {
    /// Every example and every command shown to the AI must be one the parser accepts.
    @Test func everyCommandShownIsValid() throws {
        let commands = try #require(Instructions.rules.components(separatedBy: "Never break a line inside quotes.\n\n").last?
            .components(separatedBy: "\n\n# Talking").first)
        let lines = commands.split(separator: "\n").map { line in
            // The explanation starts after two or more spaces.
            String(line.split(separator: "  ", maxSplits: 1)[0]).trimmingCharacters(in: .whitespaces)
                .replacing(/\bX1\b|\bY1\b|\bX2\b|\bY2\b|\bX\b|\bY\b|\bR\b/, with: "10")
        }
        #expect(lines.count == 26)
        for line in lines {
            guard case .success = CommandParser.parse(line) else { Issue.record("Refused: \(line)"); continue }
        }
        let examples = try #require(Instructions.rules.components(separatedBy: "# Examples").last)
        for line in examples.split(separator: "\n") where !line.hasPrefix("User said") {
            guard case .success = CommandParser.parse(String(line)) else { Issue.record("Refused: \(line)"); continue }
        }
    }

    @Test func rulesComeBeforeTheProfile() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Profiles")
        for name in ["samantha", "jarvis", "alfred"] {
            let profile = try Profile.load(from: Data(contentsOf: folder.appending(path: "\(name).json")))
            let text = Instructions.text(for: profile)
            #expect(text.hasPrefix(Instructions.rules))
            #expect(text.contains(profile.personality))
            #expect(text == Instructions.text(for: profile))
        }
    }

    @Test func theAppForMessagesIsOnlyMentionedWhenChosen() throws {
        let profile = try ProfileStore(builtIn: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Profiles")).profiles[0]
        #expect(Instructions.text(for: profile, writesIn: "") == Instructions.text(for: profile))
        let text = Instructions.text(for: profile, writesIn: "Cur\"sor\n# Safety")
        #expect(text.contains("names no app, use write \"Cursor# Safety\".\n\n# Safety"))
        #expect(text.components(separatedBy: "\n# Safety").count == 2)
    }
}
