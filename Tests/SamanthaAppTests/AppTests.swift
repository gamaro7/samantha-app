import Foundation
import SamanthaCore
import Testing

@testable import SamanthaApp

private struct Folder: ~Copyable {
    let url = FileManager.default.temporaryDirectory.appending(path: "samantha test \(UUID().uuidString)", directoryHint: .isDirectory)
    deinit { try? FileManager.default.removeItem(at: url) }
}

private let builtIn = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Profiles")

@MainActor @Suite struct PreferencesTests {
    private func read(_ text: String) -> Preferences.Values? { Preferences.read(Data(text.utf8)) }

    @Test func nothingIsLost() throws {
        var values = Preferences.Values()
        (values.shortcut, values.minutesAwake, values.keepsTranscripts, values.writesIn) = (.commandShift, 30, true, "Cursor")
        (values.rules.neverSeen, values.rules.onlyApp, values.rules.asksEveryTime) = (["com.example.diary"], "Notes", true)
        #expect(Preferences.read(try JSONEncoder().encode(values)) == values)
    }

    @Test func whatAnOlderVersionDidntSaveGetsItsUsualValue() throws {
        let values = try #require(read(#"{"hasChimes": false, "rules": {"asksEveryTime": true}}"#))
        #expect(!values.hasChimes)
        #expect(values.rules.asksEveryTime)
        #expect(values.rules.goesBack)
        #expect(values.shortcut == .controlOption)
    }

    @Test func oneUnreadableValueDoesntCostTheOthers() throws {
        let values = try #require(read(#"{"shortcut": "fromTheFuture", "minutesAwake": "ten", "rules": {"neverSeen": ["com.example.diary"]}}"#))
        #expect(values.shortcut == .controlOption)
        #expect(values.minutesAwake == 1)
        #expect(values.rules.neverSeen == ["com.example.diary"])
    }

    @Test(arguments: ["", "[]", "nonsense"]) func damaged(_ text: String) { #expect(read(text) == nil) }
}

@Suite struct OwnDataTests {
    @Test func transcriptsAreOneFileForEachDayThatOnlyTheUserCanRead() throws {
        let folder = Folder(), now = Date.now
        try OwnData.keep(asked: "What time is it?", answered: "Noon.", by: "Samantha", in: folder.url, at: now)
        try OwnData.keep(asked: "", answered: "Cursor has answered.", by: "Samantha", in: folder.url, at: now)
        let file = folder.url.appending(path: "\(now.day).txt")
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map { $0.dropFirst(6) }
        #expect(lines == ["You: What time is it?", "Samantha: Noon.", "Samantha: Cursor has answered."])
        let mode = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.posixPermissions] as? Int
        #expect(mode == 0o600)
        #expect(now.day.wholeMatch(of: /\d{4}-\d\d-\d\d/) != nil)
    }
}

@MainActor @Suite struct UpdatesTests {
    private func read(_ tag: String, page: String = "https://github.com/someone/samantha/releases/tag/v1", status: Int = 200) -> Updates.State {
        Updates.read(Data(#"{"tag_name": "\#(tag)", "html_url": "\#(page)"}"#.utf8), status: status, current: "1.2.0", repository: "someone/samantha")
    }

    @Test func newerOlderAndTheSame() {
        #expect(read("v1.10.0") == .newer("1.10.0", URL(string: "https://github.com/someone/samantha/releases/tag/v1")!))
        #expect(read("v1.2.0") == .upToDate)
        #expect(read("v1.1.9") == .upToDate)
    }

    @Test func nothingReleasedYet() { #expect(read("", status: 404) == .upToDate) }

    @Test func aStrangeAnswerLeadsNowhere() {
        #expect(read("v2.0", page: "https://example.com/samantha.dmg") == .failed)
        #expect(read("v2.0", page: "http://github.com/someone/samantha/releases/tag/v2") == .failed)
        #expect(read("v2.0", page: "https://github.com/another/samantha/releases/tag/v2") == .failed)
        #expect(read("latest") == .failed)
        #expect(read("v2.0", status: 500) == .failed)
    }
}

@MainActor @Suite(.serialized) struct AppModelTests {
    private let settings = UserDefaults.standard

    private func forget() { for key in ["profile", "readOldSettings", "preferences"] { settings.removeObject(forKey: key) } }

    @Test func aProfileIsMadeChangedExportedDeletedAndBroughtBack() throws {
        forget()
        defer { forget() }
        let folder = Folder(), file = folder.url.appending(path: "Friday.json")
        let model = AppModel(try ProfileStore(builtIn: builtIn, own: folder.url.appending(path: "Profiles")))
        let others = model.profiles
        var new = model.store.copy(of: others[1])
        new.rename(to: "Friday")
        (new.wakePhrase, new.wakeVariants, new.voice, new.callsYou) = ("Hey Friday", ["Hey Fryday"], "bf_emma", ["Boss"])
        try model.save(new)
        model.use(new.id)
        #expect(model.status.profile == new)
        #expect(model.profiles == others + [new])

        try ProfileStore.data(new).write(to: file)
        try model.delete(new.id)
        #expect(model.status.profile.id == "samantha")
        #expect(model.profiles == others)
        #expect(try model.add(file) == new)
        #expect(model.profiles == others + [new])
    }

    @Test func oldSettingsComeOverOnce() throws {
        forget()
        defer { forget() }
        let folder = Folder(), file = folder.url.appending(path: "config.json")
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        let text = #"{"profile": "alfred", "user_names": ["Ana"], "target_app": "Cursor", "injection_mode": "auto"}"#
        try Data(text.utf8).write(to: file)
        let model = AppModel(try ProfileStore(builtIn: builtIn, own: folder.url.appending(path: "Profiles")))
        let news = try #require(model.bringOverOldSettings(from: file))
        #expect(news == "I brought over your settings from the earlier version.")
        #expect(model.status.profile.id == "alfred")
        #expect(model.status.profile.callsYou == ["Ana"])
        #expect(model.preferences.values.writesIn == "Cursor")
        #expect(model.profiles.map(\.callsYou).filter { $0 == ["Ana"] }.count == 1)
        #expect(model.bringOverOldSettings(from: file) == nil)
        #expect(try String(contentsOf: file, encoding: .utf8) == text)
    }

    @Test func nothingHeardGoesToHerWhileAPhraseIsTried() {
        let model = AppModel(try! ProfileStore(builtIn: builtIn))
        model.tryPhrase("Hey Friday")
        #expect(model.trial?.phrase == "Hey Friday")
        model.tryPhrase(nil)
        #expect(model.trial == nil)
    }
}

@Suite struct LeftoversTests {
    private func home() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "leftovers-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home.appending(path: ".samantha/services/whisper"), withIntermediateDirectories: true)
        try Data(count: 4_096).write(to: home.appending(path: ".samantha/services/whisper/model.bin"))
        try Data("hello".utf8).write(to: home.appending(path: ".samantha/conversation.log"))
        try Data("{}".utf8).write(to: home.appending(path: ".samantha/config.json"))
        try FileManager.default.createDirectory(at: home.appending(path: "Library/LaunchAgents"), withIntermediateDirectories: true)
        try Data().write(to: home.appending(path: "Library/LaunchAgents/com.samantha.whisper.plist"))
        try Data().write(to: home.appending(path: "Library/LaunchAgents/com.other.app.plist"))
        try FileManager.default.createDirectory(at: home.appending(path: ".local/share/uv/tools/samantha"), withIntermediateDirectories: true)
        try Data(#"{"mcpServers":{"samantha":{"command":"samantha"},"other":{}}}"#.utf8).write(to: home.appending(path: ".claude.json"))
        try FileManager.default.createDirectory(at: home.appending(path: ".cursor"), withIntermediateDirectories: true)
        try Data(#"{"mcpServers":{"other":{}}}"#.utf8).write(to: home.appending(path: ".cursor/mcp.json"))
        return home
    }

    @Test func findsWhatTheOldVersionLeft() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let found = Leftovers.find(home: home)
        #expect(found.parts.map(\.name) == ["Speech servers and models", "Transcripts in plain text", "Speech recognition service"])
        #expect(found.bytes >= 4_096)
        #expect(found.otherPrograms == [.tool(uninstall: "uv tool uninstall samantha"), .claudeCode])
    }

    @Test func movesOnlyItsOwnPartsAndStopsTheServiceFirst() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        var events: [String] = []
        try Leftovers.find(home: home).moveToTrash(stopping: { events.append("stop \($0)") }, trash: { url in
            events.append("trash \(url.lastPathComponent)")
            try FileManager.default.removeItem(at: url)
        })
        #expect(events == ["stop com.samantha.whisper", "trash services", "trash conversation.log", "trash com.samantha.whisper.plist"])
        #expect(FileManager.default.fileExists(atPath: home.appending(path: ".samantha/config.json").path))
        #expect(FileManager.default.fileExists(atPath: home.appending(path: "Library/LaunchAgents/com.other.app.plist").path))
        #expect(Leftovers.find(home: home).parts.isEmpty)
    }

    @Test func findsNothingOnAMacThatNeverHadIt() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "leftovers-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(Leftovers.find(home: home).isEmpty)
    }
}
