import AppKit
import Foundation
import IOKit.pwr_mgt
import Metal
import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaRemote
import SamanthaSession
import SamanthaSpeech
import SamanthaTesting
import SamanthaUpdate
import Synchronization
import SwiftUI
import Testing

@testable import SamanthaApp

private struct Folder: ~Copyable {
    let url = FileManager.default.temporaryDirectory.appending(path: "samantha test \(UUID().uuidString)", directoryHint: .isDirectory)
    deinit { try? FileManager.default.removeItem(at: url) }
}

private let builtIn = BuiltInProfiles.folder

@Test func aSmallerModelOnThisMacIsNotedGently() {
    #expect(LocalModel.note(9.7) == "A 9.7B model is quick for chat and simple steps. Longer tasks go best from about 20B.")
    #expect(LocalModel.note(8)?.hasPrefix("An 8B model") == true && LocalModel.note(11)?.hasPrefix("An 11B model") == true)
    #expect(LocalModel.note(20) == nil && LocalModel.note(27.8) == nil && LocalModel.note(nil) == nil)
}

@MainActor @Test func everySettingADeviceChangesTakesEachValueItOffers() async throws {
    let store = MemorySettings()
    let preferences = Preferences(store), model = AppModel(try ProfileStore(builtIn: builtIn), preferences, own: .temporary)
    preferences.values.rules.neverSeen = ["com.apple.Safari", "com.apple.Notes"]
    func row(_ id: String) async throws -> SettingRow { try #require(await model.settingRows().first { $0.shown.id == id }) }
    var changed = Set<String>()
    for shown in await model.settingRows().map(\.shown) where [.toggle, .choice, .profile].contains(shown.kind) && shown.group == nil && shown.label != "Open at login" {
        if shown.label == "Position" { preferences.values.isMenuBarOnly = false }
        for wanted in (shown.options ?? ["On", "Off"]).filter({ $0 != shown.value }) + [shown.value] where try await row(shown.id).shown.takes(wanted) {
            #expect(try await row(shown.id).set?(wanted) == nil)
            #expect(try await row(shown.id).shown.value == wanted, "\(shown.id)")
            changed.insert(shown.label)
        }
    }
    #expect(changed.isSuperset(of: ["Shortcut", "Face to Face", "Comes up after", "Show the work", "Keep this Mac awake", "Chimes", "Menu bar only", "Position", "Size", "Character", "Wake phrase", "Stay awake for", "Daily limit"]))
    #expect(changed.isSuperset(of: ["Ask before", "Work in", "Pace", "Write messages in", "Terminal commands", "Cover", "Cover shows", "Keep history", "Remember past conversations"]))
    let never = "Control/Apps she never looks at"
    #expect(try await row(never).shown.options == ["Notes", "Safari"])
    _ = try await row(never).set?("Safari")
    #expect(preferences.values.rules.neverSeen == ["com.apple.Notes"])
}

@MainActor @Test func nothingShowsThroughTheCover() throws {
    let screen = try #require(NSScreen.screens.first)
    for look in Cover.Look.allCases {
        let window = Cover.window(over: screen, look, accent: "#C4452D"), view = try #require(window.contentView)
        #expect(window.frame == screen.frame && window.backgroundColor.alphaComponent == 1)
        #expect(window.alphaValue < 1, "macOS tells the apps behind a solid window that nobody sees them, and they stop drawing")
        #expect((1 - window.alphaValue) * 1_023 < 0.5, "White behind it changes no step of a 10-bit screen")
        view.layoutSubtreeIfNeeded()
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        let alphas = stride(from: 0, to: picture.pixelsHigh, by: 7).flatMap { y in stride(from: 0, to: picture.pixelsWide, by: 7).map { picture.colorAt(x: $0, y: y)?.alphaComponent ?? 0 } }
        #expect(alphas.count > 1_000 && alphas.allSatisfy { $0 == 1 }, "\(look.rawValue): \(alphas.count { $0 < 1 }) of \(alphas.count) spots let something through")
        window.close()
    }
}

@MainActor @Test func withTheCoverOffTheScreensStayVisibleAndTheLookWaits() throws {
    let store = MemorySettings(), cover = Cover()
    let preferences = Preferences(store)
    #expect(preferences.values.cover == .animation)
    preferences.values.coverLook = .black
    preferences.values.hasCover = false
    #expect(Preferences(store).values.cover == nil && Preferences(store).values.coverLook == .black)
    let rows = [PhoneSetting.cover(preferences.values), .coverShows(preferences.values)]
    #expect(rows.map(\.value) == ["Off", "Black"] && rows.map(\.isDisabled) == [false, true])
    cover.wear(.black, accent: "#C4452D")
    #expect(cover.windows.isEmpty, "Nothing is covered while no device uses the Mac")
}

@MainActor @Test func theIconDrawsForHoursWithoutGettingDeeper() {
    let brush = IconBrush(), drawn = Mutex(0)
    brush.move {
        drawn.withLock { $0 += 1 }
        return nil
    }
    for _ in 0..<200_000 { brush.draw() }
    #expect(drawn.withLock { $0 } > 200_000)
}

@MainActor @Test func readingHerSettingsForTheAITakesNoTime() async throws {
    let model = AppModel(try ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder)
    var fastest = Duration.seconds(60)
    for _ in 0..<30 {
        let started = ContinuousClock.now
        _ = await model.ownSettings()
        fastest = min(fastest, .now - started)
    }
    #expect(fastest < .milliseconds(50))
}

@MainActor @Test func theAIReadsHerSettingsButNothingPrivate() async throws {
    let store = MemorySettings()
    let preferences = Preferences(store), model = AppModel(try ProfileStore(builtIn: builtIn), preferences, own: .temporary)
    preferences.values.rules.neverSeen = ["com.apple.Safari"]
    preferences.values.faceAfter = 0.25
    let told = await model.ownSettings(), shown = await model.settingRows().map(\.shown)
    let labels = Set(told.map(\.label)), changeable = shown.filter { [.toggle, .choice].contains($0.kind) && $0.group == nil }.map(\.label)
    #expect(labels.isSuperset(of: changeable) && labels.isSuperset(of: ["Remote", "Character", "AI in use", "Version"] + Permission.allCases.map(\.name)))
    #expect(told.first { $0.label == "Comes up after" }?.value == "15 seconds")
    #expect(labels.isDisjoint(with: ["Used today", "Apps she never looks at", "What she knows", "Calls you", "Personality", "How it speaks"]))
    let list = OwnSetting.list(told), devices = SoundUse.allCases.flatMap { model.soundDevices[$0].all.map(\.name) }
    #expect(!list.contains("Safari\n") && !devices.contains(where: list.contains))
    #expect(list.count < 6_000, "\(list.count) characters:\n\(list)")
}

private func withoutTheMacs(_ choice: String) -> String { choice.replacing(/\ \(.*\)$/, with: "") }

@MainActor private func aiSettings(_ connection: Connection, in store: MemorySettings = MemorySettings()) throws -> AISettings {
    store.set(try JSONEncoder().encode(connection), forKey: "connection")
    store.set(try connection.local.map { try JSONEncoder().encode($0) }, forKey: "local-model")
    return AISettings(settings: store, folder: Folder().url)
}

@MainActor @Test func everySettingIsTriedByVoiceWithTheChoicesItHas() async throws {
    let store = MemorySettings(), others = ["Work in", "Write messages in", "Microphone", "Speaker"]
    let model = AppModel(try ProfileStore(builtIn: builtIn), Preferences(store), own: .temporary, ai: try aiSettings(Connection(.deepSeek)))
    func line(_ pane: String, _ label: String, _ options: [String]) -> String {
        "\(pane), \(label): " + (others.contains(label) ? options.prefix(1).map(withoutTheMacs) : options).map { $0.filter { $0.isLetter || $0.isNumber } }.joined(separator: ", ")
    }
    let real = await model.settingRows().map(\.shown).filter { [.toggle, .choice].contains($0.kind) && $0.group == nil }.map { line($0.pane, $0.label, $0.options ?? []) }
    let tried = SimulatedMac.Own.panes.flatMap { pane, controls in controls.map { line(pane.rawValue, $0.label, $0.options) } }
    #expect(Set(tried) == Set(real + [line("Remote", "Remote", [])]))
}

@MainActor @Test func thePretendMacGreysOutWhatHerSettingsDo() async throws {
    let store = MemorySettings(), preferences = Preferences(store), others = ["Face to Face", "Menu bar only", "Cover"]
    let model = AppModel(try ProfileStore(builtIn: builtIn), preferences, own: .temporary, ai: try aiSettings(Connection(.deepSeek)))
    for isOn in [true, false] {
        (preferences.values.hasFace, preferences.values.isMenuBarOnly, preferences.values.hasCover) = (isOn, isOn, isOn)
        var own = SimulatedMac.World().own
        for other in others { own.values[other] = isOn ? "On" : "Off" }
        func held(_ settings: [OwnSetting]) -> [String] { settings.compactMap { setting in setting.until.map { "\(setting.label) until \($0)" } } }
        let real = held(await model.settingRows().compactMap(\.told))
        #expect(held(own.settings) == real && !real.isEmpty)
    }
}

@Test func theWebsiteAndTheReadMeSayTheSameAboutHerOnce() throws {
    let root = URL(filePath: #filePath).appending(path: "../../..").standardizedFileURL
    let lines = ["Your own AI at home.", "A voice assistant that lives on your Mac, uses your apps and answers you on any device.",
                 "With a model on your Mac, nothing goes to an AI cloud, and there's no AI bill.", "Or add your own key for Claude, DeepSeek or OpenAI.",
                 "A free, open-source alternative to OpenAI's Skydive.", "asks before anything risky", "Tell Amy on WhatsApp I'm running ten minutes late."]
    for (page, start) in [("README.md", "<h1"), ("docs/index.html", "<body")] {
        let text = try String(contentsOf: root.appending(path: page), encoding: .utf8)
        let told = text[try #require(text.range(of: start)).lowerBound...].replacing(/<[^>]*>/, with: "").replacing("’", with: "'").replacing("&#8209;", with: "-").replacing(/\s+/, with: " ")
        for line in lines { #expect(told.ranges(of: line).count == 1, "\(page): \(line)") }
    }
}

@MainActor @Test func theWebsiteAndTheReadMeShowEverySettingAsItStarts() async throws {
    let store = MemorySettings(), root = URL(filePath: #filePath).appending(path: "../../..").standardizedFileURL
    let model = AppModel(try ProfileStore(builtIn: builtIn), Preferences(store), own: .temporary)
    let site = try String(contentsOf: root.appending(path: "docs/site.js"), encoding: .utf8).replacing(/\$\{(s|she\(\)\[0\])\}/, with: "she")
    let layout = try #require(site.firstMatch(of: /const layout=\{place:'([^']*)',size:'([^']*)',isBar:(true|false)\}/)).output
    let rows = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8).split(separator: "\n").filter { $0.hasPrefix("|") }
    for setting in await model.settingRows().map(\.shown) where [.toggle, .choice].contains(setting.kind) && setting.group == nil {
        let start = withoutTheMacs(setting.value)
        let row = rows.first { $0.contains("| **\(setting.label)** |") }?.components(separatedBy: "** |").last ?? ""
        let told = (setting.options ?? ["On", "Off"]).map(withoutTheMacs).compactMap { option in row.firstRange(of: option).map { ($0.lowerBound, option) } }.min { $0.0 < $1.0 }?.1
        #expect(told == start, "README.md, \(setting.label)")
        let drawn = ["r('\(setting.label)'", "r(`\(setting.label)`", "<span>\(setting.label)<"].lazy.compactMap { site.firstRange(of: $0) }.first.map { site[$0.upperBound...] }
        let shown = switch drawn?.firstMatch(of: /sw\((true|false)|pop\('([^']*)'\)|(layout\.isBar)|choice\('(Position|Size)'/)?.output {
        case (_, let isOn?, _, _, _)?: isOn == "true" ? "On" : "Off"
        case (_, _, let choice?, _, _)?: String(choice)
        case (_, _, _, .some, _)?: layout.3 == "true" ? "On" : "Off"
        case (_, _, _, _, let part?)?: String(part == "Size" ? layout.2 : layout.1)
        default: "nothing"
        }
        #expect(shown == start, "docs/site.js, \(setting.label)")
    }
}

@MainActor @Test func aDeviceEditsAProfileAndIsToldWhatIsWrong() throws {
    let store = MemorySettings(), own = Folder()
    let model = AppModel(try ProfileStore(builtIn: builtIn, own: own.url), Preferences(store), own: .temporary)
    let voice = try #require(SpokenVoice["bm_lewis"]), before = try #require(model.profiles.first { $0.name == "Jarvis" })
    #expect(model.edit("Jarvis", ["Calls you": "Tony, the “boss”", "Voice": ProfileEditor.name(of: voice), "Personality": "Dry \"wit\".\nShort."]) == nil)
    let after = try #require(model.profiles.first { $0.name == "Jarvis" })
    #expect(after.callsYou == ["Tony", "the “boss”"] && after.voice == voice.id && after.personality == "Dry \"wit\".\nShort.")
    #expect(after.wakePhrase == before.wakePhrase && after.accentColor == before.accentColor && after.speakingRules == before.speakingRules)
    #expect(model.edit("Jarvis", ["Name": ""]) == "Choose a name that isn’t an everyday word.")
    #expect(model.edit("Nobody", ["Name": "Amy"]) == "This character is gone.")
    #expect(model.profiles.first { $0.name == "Jarvis" } == after)
}

@MainActor @Test func thinkingOffersTheLevelsOfTheAIInUse() async throws {
    let store = MemorySettings()
    func row(_ connection: Connection?) -> [String] {
        let row = PhoneSetting.thinking(connection)
        return [row.value, row.options?.joined(separator: ", ") ?? "", row.until ?? "ready"]
    }
    #expect(row(nil) == ["Off", "Off", "an AI is connected"])
    #expect(row(Connection(.claude, level: "xhigh")) == ["Extra high", "Off, Low, Medium, High, Extra high, Max", "ready"])
    #expect(row(Connection(.deepSeek, level: "medium")) == ["Off", "Off, Low, High, Max", "ready"])
    func local(_ levels: [String]?) -> Connection { Connection(.local, level: levels?.last, local: LocalModel(name: "seeing:9b", levels: levels)) }
    #expect(row(local(["on"])) == ["On", "Off, On", "ready"] && row(local(["low", "ultra"])) == ["Ultra", "Off, Low, Ultra", "ready"])
    #expect(row(local([])) == ["Off", "Off", "the AI in use can think"] && row(local(nil)) == row(local([])))
    #expect(PhoneSetting.thinking(local([])).note == "The AI in use can’t think" && PhoneSetting.thinking(local(["on"])).note == PhoneSetting.thinking(nil).note)

    let ai = try aiSettings(Connection(.deepSeek), in: store), model = AppModel(try ProfileStore(builtIn: builtIn), Preferences(MemorySettings()), own: .temporary, ai: ai)
    let thinking = try #require(await model.settingRows().first { $0.shown.label == "Thinking" })
    #expect(await thinking.set?("Max") == nil && ai.connection?.level == "max")
    #expect(AISettings(settings: store, folder: Folder().url).connection?.level == "max")
    ai.use(.claude)
    #expect(ai.connection?.level == "max", "Claude has it too")
    ai.setThinking("medium")
    ai.use(.deepSeek)
    #expect(ai.connection?.level == nil)
    ai.use(.claude)
    #expect(ai.connection?.level == nil, "A level the last AI didn't have isn't brought back")
}

@MainActor @Test func aModelSavedByAnOlderVersionIsAskedOnceHowItCanThink() async throws {
    let store = MemorySettings(), saved = #"{"server":"http://localhost:11434/v1","name":"seeing:9b","context":32768}"#
    store.set(Data(#"{"provider":"local","isSmart":true,"local":\#(saved)}"#.utf8), forKey: "connection")
    store.set(Data(saved.utf8), forKey: "local-model")
    let ai = AISettings(settings: store, folder: Folder().url), asked = Mutex(0)
    func ask(_ answer: [String]?) async {
        await ai.findLevels { _ in
            asked.withLock { $0 += 1 }
            return answer
        }
    }
    await ask(nil)
    #expect(ai.connection?.level == nil && ai.local?.levels == nil, "Its server doesn't answer yet")
    for _ in 0..<2 { await ask(["low", "high"]) }
    #expect(asked.withLock { $0 } == 2 && ai.connection?.level == "low")
    let again = AISettings(settings: store, folder: Folder().url)
    #expect(again.connection == ai.connection && again.local?.levels == ["low", "high"])
}

@MainActor @Test func aModelSavedWithoutItsContextIsConnectedAgain() throws {
    let store = MemorySettings(), folder = Folder()
    let server = try #require(URL(string: "http://localhost:1234/v1")), unchecked = LocalModel(server: server, name: "seeing:9b")
    store.set(try JSONEncoder().encode(unchecked), forKey: "local-model")
    store.set(try JSONEncoder().encode(Connection(.local, local: unchecked)), forKey: "connection")
    let ai = AISettings(settings: store, folder: folder.url)
    ai.refresh()
    #expect(ai.connection == nil && !ai.connected.contains(.local) && ai.local == unchecked)
    var checked = unchecked
    checked.context = 32_768
    store.set(try JSONEncoder().encode(checked), forKey: "local-model")
    store.set(try JSONEncoder().encode(Connection(.local, local: checked)), forKey: "connection")
    let again = AISettings(settings: store, folder: folder.url)
    again.refresh()
    #expect(again.connection?.provider == .local && again.connected.contains(.local))
}

@Test func aModelWithTooSmallAContextIsToldHowMuchSheNeeds() {
    #expect(LocalTrial.Problem.contextTooSmall(8_192).text == "This model holds 8,192 tokens, and Samantha needs at least 32,768. Raise its context length in the server’s settings, then connect again.")
    #expect(LocalTrial.Problem.contextTooSmall(nil).text.contains("to 32,768 tokens or more"))
    #expect(LocalTrial.Problem.contextUnknown.text.contains("doesn’t say how much context") && LocalTrial.Problem.contextUnknown.text.contains("32,768"))
}

@MainActor @Suite struct PreferencesTests {
    private func read(_ text: String) -> Preferences.Values? { Preferences.read(Data(text.utf8)) }

    @Test func nothingIsLost() throws {
        var values = Preferences.Values()
        (values.shortcut, values.minutesAwake, values.historyDays, values.remembers, values.writesIn) = (.controlOptionCommand, 30, 365, false, "Cursor")
        (values.rules.neverSeen, values.rules.onlyApp, values.rules.asksEveryTime) = (["com.example.diary"], "Notes", true)
        (values.pillPlace, values.pillSize) = (.bottomRight, .small)
        #expect(Preferences.read(try JSONEncoder().encode(values)) == values)
    }

    @Test func whatAnOlderVersionDidntSaveGetsItsUsualValue() throws {
        let values = try #require(read(#"{"hasChimes": false, "rules": {"asksEveryTime": true}}"#))
        #expect(!values.hasChimes)
        #expect(values.rules.asksEveryTime)
        #expect(values.rules.goesBack)
        #expect(values.shortcut == .controlOption)
        #expect(values.pillPlace == .top && values.pillSize == .large)
    }

    @Test func oneUnreadableValueDoesntCostTheOthers() throws {
        let values = try #require(read(#"{"shortcut": "fromTheFuture", "minutesAwake": "ten", "rules": {"neverSeen": ["com.example.diary"]}}"#))
        #expect(values.shortcut == .controlOption)
        #expect(values.minutesAwake == 5)
        #expect(values.rules.neverSeen == ["com.example.diary"])
    }

    @Test(arguments: ["", "[]", "nonsense"]) func damaged(_ text: String) { #expect(read(text) == nil) }
}

@MainActor @Test func previewsStandStillUntilTheirWindowShows() async throws {
    final class Seen { var isOnScreen: Bool? }
    struct Probe: View {
        let seen: Seen
        @Environment(\.isOnScreen) private var isOnScreen
        var body: some View { Color.clear.frame(width: 10, height: 10).onAppear { seen.isOnScreen = isOnScreen } }
    }
    let seen = Seen(), window = AppWindow("Test") { Probe(seen: seen) }
    window.make()
    for _ in 0..<2_000 where seen.isOnScreen == nil { try await Task.sleep(for: .milliseconds(10)) }
    #expect(seen.isOnScreen == false)
}

@Suite struct DeviceIconTests {
    @Test(arguments: [("Safari on iPhone", "iphone"), ("Chrome on Android", "iphone"), ("Safari on iPad", "ipad"), ("Chrome on Mac", "laptopcomputer"), ("Edge on Windows", "laptopcomputer"), ("A device", "iphone")])
    func eachDeviceHasAnIconOfItsOwnKind(name: String, icon: String) {
        #expect(symbol(for: name) == icon)
        #expect(NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil)
    }
}

@Suite struct ShortcutTests {
    private func macOS(_ enabled: Bool, keyCode: Int = 49, flags: Int) -> [String: Any] {
        ["61": ["enabled": enabled, "value": ["parameters": [32, keyCode, flags], "type": "standard"]]]
    }

    @Test func keysThatMacOSHasTurnedOnAreTaken() {
        let controlOption = 0x40000 | 0x80000
        #expect(Shortcut.Keys.controlOption.isUsedByMacOS(macOS(true, flags: controlOption)))
        #expect(Shortcut.Keys.controlOption.isUsedByMacOS(macOS(true, flags: controlOption | 0x800000)))
        #expect(!Shortcut.Keys.controlOption.isUsedByMacOS(macOS(false, flags: controlOption)))
        #expect(!Shortcut.Keys.controlOption.isUsedByMacOS(macOS(true, keyCode: 36, flags: controlOption)))
        #expect(!Shortcut.Keys.controlOptionCommand.isUsedByMacOS(macOS(true, flags: controlOption)))
        #expect(!Shortcut.Keys.controlOption.isUsedByMacOS(["x": "damaged"]))
    }

    @Test func everyChoiceIsDifferent() {
        #expect(Set(Shortcut.Keys.allCases.map(\.flags.rawValue)).count == Shortcut.Keys.allCases.count)
    }
}

@MainActor @Suite struct UpdatesTests {
    private static let page = URL(string: "https://github.com/someone/samantha/releases/tag/v1")!
    private static let new = Release(version: "1.10.0", page: page, image: nil)

    private func read(_ tag: String, page: String = page.absoluteString, status: Int = 200) -> Updates.State {
        Updates.read(Data(#"{"tag_name": "\#(tag)", "html_url": "\#(page)"}"#.utf8), status: status, current: "1.2.0", repository: "someone/samantha")
    }

    @Test func newerOlderAndTheSame() {
        #expect(read("v1.10.0") == .newer(Self.new, byHand: nil))
        #expect(read("v1.2.0") == .upToDate)
        #expect(read("v1.1.9") == .upToDate)
    }

    @Test func nothingReleasedYet() { #expect(read("", status: 404) == .upToDate) }

    @Test func aStrangeAnswerLeadsNowhere() {
        #expect(read("v2.0", page: "https://example.com/samantha.dmg") == .unreachable)
        #expect(read("v2.0", page: "http://github.com/someone/samantha/releases/tag/v2") == .unreachable)
        #expect(read("v2.0", page: "https://github.com/another/samantha/releases/tag/v2") == .unreachable)
        #expect(read("latest") == .unreachable)
        #expect(read("v2.0", status: 500) == .unreachable)
    }

    @Test func everyStateSaysAndOffersWhatWasDrawn() {
        let drawn: [(state: Updates.State, row: String, acts: [Updates.Act], menu: String?, act: Updates.Act?, pill: Pill.Button?, bar: Double?)] = [
            (.newer(Self.new, byHand: nil), "Version 1.10.0 is available", [.update], "Update to 1.10.0", .update, nil, nil),
            (.downloading(Self.new, 11_800_000, of: 29_500_000), "Downloading 1.10.0, 12 of 30 MB", [.cancel], "Downloading 1.10.0, 12 of 30 MB", nil, nil, 0.4),
            (.checking(Self.new), "Checking 1.10.0", [], "Checking 1.10.0", nil, nil, 1),
            (.waiting(Self.new), "1.10.0 is ready, and goes in once Jarvis is free", [.cancel], "1.10.0 goes in once Jarvis is free", nil, nil, nil),
            (.failed(Self.new, .stopped), "The download stopped. Check the internet", [.download, .tryAgain], "Update to 1.10.0", .tryAgain, .retry, nil),
            (.failed(Self.new, .didNotStart("1.10.0", back: "1.2.0")), "1.10.0 didn’t start, so 1.2.0 is back", [.download], "Version 1.10.0 is available…", .download, .download, nil),
            (.failed(Self.new, .diskFull), "There isn’t enough free space on this Mac", [.download], "Version 1.10.0 is available…", .download, .download, nil),
            (.failed(Self.new, .notHers), "The new version isn’t signed as Samantha, so it wasn’t installed", [.look], nil, nil, .dismiss, nil),
            (.newer(Self.new, byHand: .builtHere), "Version 1.10.0 is available. This copy was built on this Mac, so it can’t update itself", [.download], "Version 1.10.0 is available…", .download, nil, nil),
            (.newer(Self.new, byHand: .readOnlyPlace), "Version 1.10.0 is available. To update here, move Samantha to Applications first", [.download], "Version 1.10.0 is available…", .download, nil, nil),
            (.nowhere, "This copy was built without a place to look for updates", [], nil, nil, nil, nil), (.upToDate, "Not checked yet", [.look], nil, nil, nil, nil), (.unreachable, "GitHub couldn’t be reached", [.look], nil, nil, nil, nil),
        ]
        for (state, words, acts, menu, act, button, bar) in drawn {
            let row = state.row("Jarvis", checked: nil), line = state.menuLine("Jarvis"), pill = Updates(state).pill
            #expect(row.words == words && row.acts == acts && row.isProblem == (button != nil), "\(words)")
            #expect(line?.words == menu && line?.act == act && state.fraction == bar, "\(words)")
            #expect(pill?.button == button && pill.map { $0.text.text == words && $0.form == .problem && $0.leavesByItself } != false, "\(words)")
        }
    }

    @Test func aCopyBuiltHereSaysWhyAndFetchesNothing() async throws {
        let updates = Updates(.newer(Self.new, byHand: nil))
        updates.leave = { Issue.record("She let go"); return true }
        updates.press(.update)
        #expect(updates.state == .downloading(Self.new, 0, of: 0))
        for _ in 0..<2_000 where updates.state.fraction != nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(updates.state == .failed(Self.new, .builtHere) && updates.pill?.button == .download)
    }
}

@MainActor @Suite(.serialized) struct AppModelTests {
    private let settings = UserDefaults.standard

    private func forget() { for key in ["profile", "preferences"] { settings.removeObject(forKey: key) } }

    @Test func aProfileIsMadeChangedExportedDeletedAndBroughtBack() throws {
        forget()
        defer { forget() }
        let folder = Folder(), file = folder.url.appending(path: "Friday.json")
        let model = AppModel(try ProfileStore(builtIn: builtIn, own: folder.url.appending(path: "Profiles")), in: OwnData.temporary.folder)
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

    @Test func everyLaunchListensForHerNameAgain() {
        AppModel(try! ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder).setMuted(true)
        #expect(!AppModel(try! ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder).isMuted)
    }

    @Test func aPermissionTurnedOffIsAskedForUntilItIsBack() {
        let model = AppModel(try! ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder), all = Set(Permission.allCases)
        model.recheckPermissions(all)
        #expect(model.missing == nil && model.problem == nil && model.canHear)
        model.recheckPermissions([.microphone, .accessibility])
        #expect(model.missing == .screenRecording && model.problem == .notAllowed(.screenRecording) && !model.canHear)
        #expect(model.pill?.button == .allow)
        model.recheckPermissions([.accessibility])
        #expect(model.problem == .notAllowed(.microphone))
        model.recheckPermissions(all)
        #expect(model.missing == nil && model.problem == nil)
    }

    @Test func aSilentMicrophoneIsToldOnceAndGoesWithTheFirstSound() async {
        let model = AppModel(try! ProfileStore(builtIn: builtIn), Preferences(MemorySettings()), own: .temporary, isLocked: { false })
        model.recheckPermissions(Set(Permission.allCases))
        await model.changed(.silent(microphone: "Desk"))
        #expect(model.problem == .silentMicrophone && !model.canHear && model.pill?.button == .dismiss)
        await model.changed(.sounds)
        #expect(model.problem == nil && model.canHear)
        await model.changed(.silent(microphone: "Desk"))
        #expect(model.problem == nil)
        await model.changed(.silent(microphone: "Headset"))
        #expect(model.problem == .silentMicrophone)
    }

    @Test func aSilentMicrophoneHidesNoOtherProblemAndIsNotToldWhileMuted() async {
        let model = AppModel(try! ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder)
        model.recheckPermissions(Set(Permission.allCases))
        model.problem = .shortcutTaken
        await model.changed(.silent(microphone: "Desk"))
        #expect(model.problem == .shortcutTaken)
        await model.changed(.sounds)
        #expect(model.problem == .shortcutTaken)
        model.problem = nil
        model.setMuted(true)
        await model.changed(.silent(microphone: "Desk"))
        #expect(model.problem == nil)
    }

    @Test func nothingButEmptySamplesStaysEmptyWhenResampled() throws {
        let resampler = Resampler(from: 48_000, to: 16_000)
        _ = try resampler.convert((0..<4_800).map { sin(Float($0) / 20) })
        _ = try resampler.convert([Float](repeating: 0, count: 4_800))
        #expect(try resampler.convert([Float](repeating: 0, count: 4_800)).allSatisfy { $0 == 0 })
    }

    @Test func theMacIsKeptFromSleepingOnlyWhileTheSettingIsOn() {
        func isHeld(_ kind: String = kIOPMAssertPreventUserIdleSystemSleep) -> Bool {
            var all: Unmanaged<CFDictionary>?
            guard IOPMCopyAssertionsByProcess(&all) == kIOReturnSuccess, let mine = (all?.takeRetainedValue() as? [Int: [[String: Any]]])?[Int(getpid())] else { return false }
            let kinds = mine.filter { $0[kIOPMAssertionNameKey] as? String == "Keep this Mac awake" }.compactMap { $0[kIOPMAssertionTypeKey] as? String }
            return kinds.contains(kind)
        }
        let keepAwake = KeepAwake("Keep this Mac awake")
        #expect(Preferences.Values().keepsMacAwake && !isHeld())
        keepAwake.isOn = true
        #expect(isHeld() && isHeld(kIOPMAssertPreventUserIdleDisplaySleep))
        keepAwake.keepsDisplayOn = false
        #expect(isHeld() && !isHeld(kIOPMAssertPreventUserIdleDisplaySleep), "A locked Mac may turn its display off")
        keepAwake.keepsDisplayOn = true
        #expect(isHeld(kIOPMAssertPreventUserIdleDisplaySleep))
        keepAwake.isOn = false
        #expect(!isHeld())
    }

    @Test func aTimeSheNoLongerOffersBecomesTheClosestOne() throws {
        let store = MemorySettings()
        for (saved, minutes) in [("1", 1.0), ("5", 5), ("20", 15), ("25", 30), ("120", 60), ("300", 300)] {
            store.set(Data(#"{"faceAfter":\#(saved),"minutesAwake":\#(saved)}"#.utf8), forKey: "preferences")
            let values = Preferences(store).values
            #expect(values.faceAfter == minutes && values.minutesAwake == minutes, "\(saved)")
        }
        for (minutes, _) in PhoneSetting.times {
            Preferences(store).values.faceAfter = minutes
            Preferences(store).values.minutesAwake = minutes
            let values = Preferences(store).values
            #expect(values.faceAfter == minutes && values.minutesAwake == minutes)
        }
    }

    @Test func sheComesUpOnlyWhenNobodyTouchedTheMacAndNobodySentHerAwayForThatLong() {
        #expect(PhoneSetting.times.map { 60 * $0.0 } == [5, 15, 30, 60, 300, 900, 1_800, 3_600, 10_800, 18_000])
        #expect(PhoneSetting.times.map(\.1) == ["5 seconds", "15 seconds", "30 seconds", "1 minute", "5 minutes", "15 minutes", "30 minutes", "1 hour", "3 hours", "5 hours"])
        #expect(Preferences.Values().hasFace && Preferences.Values().faceAfter == 5 && Preferences.Values().showsWork)
        #expect(FaceKeeper.isDue(idle: 300, sentAway: 86_400, after: 300) && !FaceKeeper.isDue(idle: 299, sentAway: 86_400, after: 300))
        #expect(!FaceKeeper.isDue(idle: 4_000, sentAway: 120, after: 300) && !FaceKeeper.isDue(idle: 3_599, sentAway: 9_000, after: 3_600))
    }

    @Test func onlyWorkBringsUpAWindowFaceToFaceAndNeverJustTalking() throws {
        var status = Session.Status(profile: try #require(try ProfileStore(builtIn: builtIn)["samantha"])), turn = FaceKeeper.Turn()
        func follow(_ state: Session.State, isWorking: Bool = false) -> Bool {
            (status.state, status.isWorking) = (state, isWorking)
            return turn.follow(status)
        }
        for state in [Session.State.listening, .thinking, .speaking, .thinking, .speaking, .thinking, .speaking] {
            #expect(!follow(state) && turn.worksSince == nil, "Talking without a pause, \(state)")
        }
        #expect(turn.isBusy && follow(.listening) && !turn.isBusy)

        #expect(!follow(.thinking) && !follow(.acting, isWorking: true))
        let since = try #require(turn.worksSince)
        #expect(!follow(.speaking, isWorking: true) && !follow(.thinking, isWorking: true) && !follow(.acting, isWorking: true) && turn.worksSince == since)
        #expect(!follow(.thinking) && !follow(.acting, isWorking: true) && turn.worksSince == since, "Someone else talks while she works")
        #expect(!follow(.speaking) && turn.worksSince == since, "Her window stays while she says how it went")
        #expect(follow(.thinking) && turn.worksSince == nil && turn.isBusy, "Then talking again takes it away")
        #expect(!follow(.speaking) && follow(.asleep) && !turn.isBusy)
    }

    @Test func aDeviceIsToldWhatSheWaitsForOrIsMissing() {
        let model = AppModel(try! ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder)
        model.recheckPermissions(Set(Permission.allCases))
        #expect(model.notReady(isLoaded: false) == "Samantha is getting ready" && model.notReady(isLoaded: true) == nil)
        model.recheckPermissions([.microphone, .screenRecording])
        #expect(model.notReady(isLoaded: true) == "Samantha needs Accessibility" && model.remote.notReady() == "Samantha needs Accessibility")
    }

    @Test func nothingIsAskedForWhileSettingUpOrOverAnotherProblem() {
        let model = AppModel(try! ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder)
        model.isSettingUp = true
        model.recheckPermissions([.microphone])
        #expect(model.missing == .accessibility && model.problem == nil)
        model.isSettingUp = false
        model.problem = .shortcutTaken
        model.recheckPermissions(Set(Permission.allCases))
        #expect(model.problem == .shortcutTaken)
    }

    @Test func everyStepIsRefusedWhileAPermissionIsMissing() async {
        let hands = GuardedHands(computer: Computer(isAssistant: { _ in false }), missing: { .accessibility }, face: { nil })
        let request = UserRequest("scroll down"), refusal = "Allow Accessibility in System Settings first."
        for outcome in [await hands.perform(.scroll(.down, .normal), for: request), await hands.perform(.click(x: 10, y: 10, .left), for: request)] {
            guard case .problem(let said, _) = outcome else { Issue.record("\(outcome) wasn't refused"); continue }
            #expect(said == refusal)
        }
        await #expect(throws: Problem(refusal)) { try await hands.look() }
        await #expect(throws: Problem(refusal)) { try await hands.photograph(longEdge: 1600) }
    }

    @Test func nothingHeardGoesToHerWhileAPhraseIsTried() {
        let model = AppModel(try! ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder), phrase = HearingEvent.finished("Hey Friday", lastSound: .now)
        #expect(!model.isTrying(phrase))
        model.tryPhrase("Hey Friday")
        for event in [HearingEvent.started, .paused, phrase, .nothing] { #expect(model.isTrying(event), "\(event)") }
        #expect(model.trial?.heard == 1)
        model.tryPhrase(nil)
        #expect(!model.isTrying(phrase))
    }
}

@Suite struct PillTests {
    @Test func aTaskStaysOnItsStepsUntilItEnds() throws {
        var status = Session.Status(profile: try #require(try ProfileStore(builtIn: builtIn)["samantha"]))
        status.state = .thinking
        #expect(Pill(status, isSlow: false)?.text.text == "Thinking")
        (status.state, status.doing, status.steps) = (.acting, "Opening Safari", ["Opening Safari"])
        let step = Pill(status, isSlow: false)
        #expect(step?.form == .acting && step?.text.text == "Opening Safari")
        status.state = .thinking
        #expect(Pill(status, isSlow: false) == step, "No going back to Thinking between steps")
        (status.state, status.doing, status.steps) = (.acting, "Typing in the search field", ["Opening Safari", "Typing in the search field"])
        let second = Pill(status, isSlow: false)
        status.state = .thinking
        #expect(Pill(status, isSlow: false) == second)
    }

    @Test func noLineEndsInADot() {
        let notices = [Session.limitReached, Session.notice(for: URLError(.notConnectedToInternet))]
        let problems: [AppModel.Problem] = [.notAllowed(.microphone), .noMicrophone, .silentMicrophone, .notConnected(.microphone, "AirPods Pro"), .notConnected(.speaker, "Living Room"), .shortcutTaken, .downloadStopped, .downloadDamaged, .diskFull(gigabytes: 3), .notStarted]
        let pills = notices.map { Pill($0) } + problems.map(\.pill) + [
            Pill(hearing: LiveText(settled: ["Scroll"], changing: ["down."])), Pill(.speaking, "Done."),
            Pill(asking: Question("Close this in Notes? It has unsaved work.", yes: "Close", no: "Keep it open")),
        ]
        for pill in pills { #expect(!pill.text.text.hasSuffix("."), "\(pill.text.text)") }
    }

    @Test func onlyWordsStillBeingHeardChangeInPlace() {
        let words = Pill(hearing: LiveText(final: "Search")), more = Pill(hearing: LiveText(final: "Search for trains"))
        #expect(words.message == more.message)
        for (one, next) in [(Pill(hearing: LiveText()), words), (Pill(.acting, "Opening Safari"), Pill(.speaking, "Done")), (Pill(.speaking, "One"), Pill(.speaking, "Two"))] {
            #expect(one.message != next.message)
        }
    }

    @Test func whileSheIsBusyItSaysOnlyWhatSheIsDoing() throws {
        let steps = ["Opening Safari", "Pressing Search"]
        let cases: [(Session.State, [String], isSlow: Bool, String, whenMuted: String?)] = [
            (.thinking, [], false, "Thinking", nil), (.thinking, [], true, "Still waiting", nil),
            (.acting, steps, false, "Pressing Search", nil), (.thinking, steps, false, "Pressing Search", nil), (.thinking, steps, true, "Still waiting", nil),
            (.speaking, [], false, "All done", nil), (.paused, steps, false, "Paused. Say “continue”", "Paused. Type “continue”"),
        ]
        var status = Session.Status(profile: try #require(try ProfileStore(builtIn: builtIn)["samantha"]))
        (status.doing, status.saying) = ("Pressing Search", "All done.")
        for (state, steps, isSlow, text, whenMuted) in cases {
            for isMuted in [false, true] {
                (status.state, status.steps, status.hears) = (state, steps, !isMuted)
                let pill = try #require(Pill(status, isSlow: isSlow))
                #expect(pill.text.text == (isMuted ? whenMuted ?? text : text) && pill.detail == nil && !pill.waitsForYou, "\(state) \(steps.count) \(isSlow) \(isMuted)")
            }
        }
    }
}

@MainActor @Suite struct MenuBarOnlyTests {
    private static let message = Question("Send this to Amy in Messages?", detail: "Running late.", yes: "Send", no: "Don’t send")
    private static let long = Question("Send this to Amy in Messages?", detail: String(repeating: "very late ", count: 40), yes: "Send", no: "Don’t send")
    private static let erase = Question("Delete “Taxes”?", yes: "Delete", no: "Keep it", needsHand: true)
    private static let accent = Accent("#D73B23")

    private func alone() throws -> AppModel {
        let store = MemorySettings()
        return AppModel(try ProfileStore(builtIn: builtIn), Preferences(store), own: .temporary)
    }

    @Test func onlyTheIconMovesUntilThePillIsChosen() throws {
        #expect(try alone().preferences.values.isMenuBarOnly)
        #expect(Preferences.read(Data(#"{"pillPlace": "bottomLeft"}"#.utf8))?.isMenuBarOnly == true)
        #expect(Preferences.read(Data(#"{"isMenuBarOnly": false}"#.utf8))?.isMenuBarOnly == false)
    }

    @Test func onlyWhatTheIconAndHerVoiceCannotSayComesOut() {
        let out = [
            Pill.typing, Pill(asking: Self.erase), Pill(asking: Self.long), Pill(asking: Self.message), Pill(.problem, "My voice didn’t load"),
            AppModel.Problem.notAllowed(.microphone).pill, AppModel.Problem.noMicrophone.pill, AppModel.Problem.silentMicrophone.pill, AppModel.Problem.shortcutTaken.pill, AppModel.Problem.downloadStopped.pill, Pill(Session.limitReached),
        ]
        let kept = [
            Pill(hearing: LiveText()), Pill(hearing: LiveText(final: "Search")), Pill(.thinking, "Thinking"), Pill(.acting, "Opening Safari"), Pill(.speaking, "Done"),
            Pill(.paused, "Paused"), Pill(.muted, "Microphone off", button: .unmute), Pill(.acting, "Downloading", fraction: 0.4),
        ]
        for pill in out { #expect(pill.mustShow, "\(pill.text.text)") }
        for pill in kept { #expect(!pill.mustShow, "\(pill.text.text)") }
        for pill in out.prefix(4) { #expect(!pill.leavesByItself, "\(pill.text.text) waits for the user") }
        for pill in out.dropFirst(4) { #expect(pill.leavesByItself, "\(pill.text.text)") }
    }

    @Test func aProblemComesOutOnceAndLeavesItsDot() throws {
        let model = try alone()
        #expect(model.floating == nil)
        model.download = .init(done: 212_000_000, total: 920_000_000, hearing: 0)
        #expect(model.pill != nil && model.floating == nil, "The icon counts a download by itself")
        model.download = nil
        model.problem = .shortcutTaken
        let pill = try #require(model.floating)
        model.putAway(pill)
        model.forgetWhatIsOver()
        #expect(model.floating == nil && model.pill == pill, "It went back in, and the menu still has it")
        #expect(MenuBarIcon.Look(model.pill, isAwake: false, isMuted: false, at: .now).hasDot)
        model.problem = .diskFull(gigabytes: 2)
        #expect(model.floating != nil, "Another problem comes out")
        model.forgetWhatIsOver()
        model.problem = .shortcutTaken
        #expect(model.floating == pill, "The same problem comes out again once it had gone")
        model.preferences.values.isMenuBarOnly = false
        model.putAway(pill)
        #expect(model.floating == pill, "With the pill on, nothing is put away")
    }

    @Test func aFailedUpdateIsToldWhenSheSleepsUntilItIsAnswered() throws {
        let model = try alone(), release = Release(version: "9.0.0", page: URL(string: "https://github.com")!, image: nil), failed = Updates.State.failed(release, .notHers)
        model.updates.state = failed
        let pill = try #require(model.floating)
        #expect(pill == model.updates.pill && pill.button == .dismiss)
        model.putAway(pill)
        model.forgetWhatIsOver()
        #expect(model.floating == nil && model.pill == pill, "It went back in, and the menu keeps it")
        model.problem = .shortcutTaken
        #expect(model.pill?.button == .otherShortcut, "A problem of hers comes first")
        model.press(.dismiss)
        #expect(model.pill == pill, "Only what is shown is dismissed")
        model.press(.dismiss)
        model.forgetWhatIsOver()
        #expect(model.pill == nil && model.updates.state == failed, "Settings keeps the reason")
        model.updates.state = failed
        #expect(model.floating == pill, "The next failure is told again")
    }

    @Test func aNewVersionIsToldForAMomentWithoutADot() throws {
        let model = try alone()
        model.tellUpdated()
        let pill = try #require(model.floating)
        #expect(pill.text.text == "Updated to \(Updates.current)" && !pill.waitsForYou)
        #expect(MenuBarIcon.Look(pill, isAwake: false, isMuted: false, at: .now) == MenuBarIcon.Look(.speaking))
    }

    @Test func anUpdateWaitsWhileSheIsUsed() throws {
        let model = try alone()
        #expect(model.isFree)
        for use in [\AppModel.isMenuOpen, \.isSettingUp] {
            model[keyPath: use] = true
            #expect(!model.isFree)
            model[keyPath: use] = false
        }
        model.tryPhrase("Hey Friday")
        #expect(!model.isFree)
        model.tryPhrase(nil)
        #expect(model.isFree)
    }

    @Test(arguments: [true, false], [true, false]) func theMenuKeepsItsOrderInEveryState(_ isAwake: Bool, _ isReady: Bool) throws {
        let model = try alone(), menu = NSMenu(), item = MenuBarItem(model), release = Release(version: "9.0.0", page: URL(string: "https://github.com")!, image: nil)
        func groups(isSetUp: Bool = true) -> [[String]] {
            item.fill(menu, isSetUp: isSetUp, isAwake: isAwake, isReady: isReady)
            return menu.items.split(omittingEmptySubsequences: false) { $0.isSeparatorItem }.map { $0.map { $0.keyEquivalent.isEmpty ? $0.title : "\($0.title) \($0.keyEquivalent)" } }
        }
        let rest = [
            ["Type a request… t", "Character"], ["Mute m"] + (isAwake ? ["Go to sleep"] : []) + ["Activate cover k", "Activate lock l"],
            ["History… y", "Settings… ,", "Help"], ["Quit q"],
        ]
        model.recheckPermissions(Set(Permission.allCases))
        #expect(groups() == [[model.doing, model.microphone]] + rest)
        #expect(Set(menu.items.filter { !$0.isEnabled }.map(\.title)).isSuperset(of: ["Type a request…", "Activate cover", "Activate lock"]) == !isReady)
        #expect(groups(isSetUp: false) == [["Finish setting up…"], [model.doing, model.microphone]] + rest)
        model.recheckPermissions([.microphone])
        #expect(groups() == [[model.doing, "Allow Accessibility…"]] + rest)
        model.problem = .notStarted
        #expect(groups() == [[model.doing, "Try again"]] + rest)
        model.updates.state = .newer(release, byHand: nil)
        #expect(groups(isSetUp: false) == [["Finish setting up…"], [model.doing, "Try again"]] + rest.dropLast(2) + [rest[2] + ["Update to 9.0.0"], rest[3]])
        MenuBarItem(model).fill(menu, isSetUp: false, isAwake: isAwake, isReady: isReady)
        let lines = menu.items.map(\.isSeparatorItem)
        #expect(menu.items[0].view != nil && lines[1] && !zip(lines, lines.dropFirst()).contains { $0 && $1 } && !lines.last!, "The problem at the top has a line of its own")
    }

    @Test func theUpdateLineOfTheMenuFollowsTheDownload() throws {
        let model = try alone(), menu = NSMenu(), release = Release(version: "9.0.0", page: URL(string: "https://github.com")!, image: nil)
        let item = MenuBarItem(model)
        func line() -> NSMenuItem? { menu.items.first { $0.title.contains("9.0.0") } }
        item.menuNeedsUpdate(menu)
        #expect(line() == nil)
        for (state, words, isEnabled) in [
            (Updates.State.newer(release, byHand: nil), "Update to 9.0.0", true), (.downloading(release, 1_000_000, of: 30_000_000), "Downloading 9.0.0, 1 of 30 MB", false),
            (.newer(release, byHand: .builtHere), "Version 9.0.0 is available…", true),
        ] {
            model.updates.state = state
            item.menuNeedsUpdate(menu)
            #expect(line()?.title == words && line()?.isEnabled == isEnabled)
        }
    }

    @Test func theOpenMenuTakesOverFromTheDrop() throws {
        let model = try alone(), menu = NSMenu(), problem = AppModel.Problem.shortcutTaken.pill
        model.problem = .shortcutTaken
        #expect(model.floating == problem)
        let item = MenuBarItem(model)
        func open() {
            item.menuNeedsUpdate(menu)
            item.menuWillOpen(menu)
        }
        open()
        #expect(model.floating == nil && model.pill == problem, "The menu shows it, so the drop doesn’t")
        item.menuDidClose(menu)
        #expect(model.isPutAway(problem) && model.floating == nil, "It was seen in the menu")
        open()
        model.problem = .diskFull(gigabytes: 2)
        #expect(model.floating == nil)
        item.menuDidClose(menu)
        #expect(model.floating == AppModel.Problem.diskFull(gigabytes: 2).pill, "What the menu didn’t show comes out once it is closed")
    }

    @Test func itGoesBackIntoTheIconByItselfButAQuestionStays() async throws {
        OwnWindow.launch()
        let model = try alone(), window = PillWindow(model), problem = AppModel.Problem.shortcutTaken.pill
        window.stay = .milliseconds(150)
        model.problem = .shortcutTaken
        for _ in 0..<2_000 where !model.isPutAway(problem) { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.isPutAway(problem) && model.floating == nil)
        for _ in 0..<2_000 where window.panel.isVisible { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!window.panel.isVisible)
        for pill in [Pill(asking: Self.erase), .typing] {
            window.update(pill)
            try await Task.sleep(for: .milliseconds(400))
            #expect(!model.isPutAway(pill) && window.panel.isVisible, "\(pill.text.text)")
        }
        window.update(nil)
    }

    @Test func aDropAtLaunchWaitsUntilTheIconHasItsPlace() async throws {
        OwnWindow.launch()
        let model = try alone(), screen = try #require(NSScreen.main ?? NSScreen.screens.first)
        var place: Double?
        model.iconFromRight = { place }
        let window = PillWindow(model)
        model.problem = .shortcutTaken
        try await Task.sleep(for: .milliseconds(300))
        #expect(!window.panel.isVisible)
        place = 400
        for _ in 0..<200 where !window.panel.isVisible { try await Task.sleep(for: .milliseconds(20)) }
        #expect(window.panel.isVisible && abs(window.panel.frame.midX - (screen.frame.maxX - 400)) <= 1)
        window.update(nil)
    }

    @Test func itHangsUnderTheIconAndStaysOnTheScreen() {
        let usable = NSRect(x: 0, y: 70, width: 1512, height: 874), margin = PillWindow.margin
        for icon in [40.0, 700, 1300, 1500, 1512] {
            let frame = PillWindow.frame(under: icon, in: usable, below: 944), drawn = frame.insetBy(dx: margin, dy: margin)
            #expect(usable.contains(drawn) && drawn.maxY == usable.maxY - PillWindow.gap, "\(icon)")
            for width in [120.0, 340] {
                let left = drawn.minX + Hang.start(of: width, under: icon - drawn.minX, in: drawn.width)
                let middle = min(max(icon, usable.minX + PillWindow.gap + width / 2), usable.maxX - PillWindow.gap - width / 2)
                #expect(abs(left + width / 2 - middle) < 0.001, "\(width) wide under \(icon)")
            }
        }
        let whole = NSRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(PillWindow.frame(under: 1300, in: whole, below: 944) == PillWindow.frame(under: 1300, in: usable, below: 944), "In full screen it comes from the top edge")
    }

    @Test func anIconNobodyCanSeeHasNoPlace() {
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982), notch = 663.0...849.0
        #expect(MenuBarItem.fromRight(1300, of: screen, notch: notch) == 212)
        for hidden in [700.0, -40, 1600] { #expect(MenuBarItem.fromRight(hidden, of: screen, notch: notch) == nil, "\(hidden)") }
        #expect(MenuBarItem.fromRight(700, of: screen, notch: nil) == 812)
    }

    @Test func aConnectedPhoneComesOutOnceWhileSheSleepsAndLeavesTheIconStill() throws {
        let model = try alone()
        model.remote.phoneChanged("Safari on iPhone")
        let pill = try #require(model.floating)
        #expect(pill.text.text == "Device connected" && pill.button == .disconnect && pill.detail?.hasPrefix("Safari on iPhone, since ") == true)
        model.putAway(pill)
        model.forgetWhatIsOver()
        #expect(model.floating == nil && model.pill == pill, "It went back in, and the menu keeps it")
        #expect(MenuBarIcon.Look(model.pill, isAwake: false, isMuted: false, hasPhone: true, at: .now) == MenuBarIcon.Look(nil, hasPhone: true))
        model.remote.phoneChanged(nil)
        #expect(model.pill == nil && model.floating == nil)
    }

    @Test func aConnectedPhoneShowsAsASmallPhoneInPlaceOfTheDot() throws {
        let plain = try pixels(MenuBarIcon.Look(nil), at: nil), dot = try pixels(MenuBarIcon.Look(nil, hasDot: true), at: nil)
        let phone = try pixels(MenuBarIcon.Look(nil, hasPhone: true), at: nil)
        #expect(phone != plain && phone != dot)
        #expect(try pixels(MenuBarIcon.Look(nil, hasDot: true, hasPhone: true), at: nil) == dot, "A dot asks for a click, so it comes first")
        #expect(try pixels(MenuBarIcon.Look(.listening, isFilled: true, hasPhone: true), at: 0.4) != pixels(MenuBarIcon.Look(.listening, isFilled: true), at: 0.4))
    }

    @Test func theIconSaysWhatThePillWould() {
        func look(_ pill: Pill?, awake: Bool = true, muted: Bool = false) -> MenuBarIcon.Look { MenuBarIcon.Look(pill, isAwake: awake, isMuted: muted, at: .now) }
        #expect(look(nil, awake: false) == MenuBarIcon.Look(nil))
        #expect(look(nil, awake: false, muted: true) == MenuBarIcon.Look(.muted))
        #expect(look(Pill(.thinking, "Thinking")) == MenuBarIcon.Look(.thinking, isFilled: true))
        #expect(look(Pill(.acting, "Working"), muted: true) == MenuBarIcon.Look(.acting), "Colour means the microphone is on")
        #expect(look(Pill(.acting, "Downloading", fraction: 0.23), awake: false) == MenuBarIcon.Look(.acting, count: 0.23))
        #expect(look(Pill(asking: Self.message)) == MenuBarIcon.Look(.needsYou, isFilled: true, count: 1), "A dot means that a spoken yes isn’t enough")
        #expect(look(Pill(asking: Self.erase)).hasDot && look(AppModel.Problem.noMicrophone.pill).hasDot && !look(.typing).hasDot)
        func updating(_ pill: Pill?) -> Double? { MenuBarIcon.Look(pill, isAwake: false, isMuted: false, updated: 0.4, at: .now).count }
        #expect(updating(nil) == 0.4 && updating(Pill(.acting, "Working")) == 0.4 && updating(.typing) == 0.4, "The bar goes under her icon as it is")
        #expect(updating(Pill(asking: Self.message)) == 1 && updating(AppModel.Problem.noMicrophone.pill) == nil, "A question or a problem takes its place")
        let now = Date.now, half = MenuBarIcon.Look(Pill(asking: Self.message, answerBy: now + 10), isAwake: true, isMuted: false, at: now).count ?? 0
        #expect(abs(half - 0.5) < 0.01)
    }

    private func pixels(_ look: MenuBarIcon.Look, at seconds: Double?, isDark: Bool = false) throws -> [UInt8] {
        let image = try #require(MenuBarIcon.bitmap(look, Self.accent, isDark: isDark, at: seconds, level: 0.7))
        return Array(try #require(image.dataProvider?.data) as Data)
    }

    @Test func everyIconIsDrawnInsideItsRoomAndLooksLikeNoOther() throws {
        let looks = [nil] + Band.Form.allCases.map(Optional.some)
        var seen: [[UInt8]] = []
        for form in looks {
            for isFilled in [false, true] {
                let look = MenuBarIcon.Look(form, isFilled: isFilled), still = try pixels(look, at: nil)
                #expect(still.contains { $0 != 0 } && (form == .thinking || !seen.contains(still)), "\(String(describing: form)) \(isFilled)")
                seen.append(still)
                #expect(try (pixels(look, at: 0.2) != pixels(look, at: 1.1)) == look.moves, "\(String(describing: form))")
            }
            for count in [nil, 0, 0.5, 1, 7, -1, .nan] as [Double?] {
                for seconds in [nil, 0, 0.31, 2.2, 41.7, -12.3, 1e9] as [Double?] {
                    let tile = CGRect(origin: .zero, size: MenuBarIcon.tile.size)
                    for piece in MenuBarIcon.pieces(MenuBarIcon.Look(form, count: count), at: seconds, level: 1) {
                        for spot in piece.spots { #expect(tile.contains(CGPoint(x: spot.x, y: spot.y)), "\(String(describing: form)) \(spot.x) \(spot.y)") }
                    }
                }
            }
        }
    }

    @Test func whatSheDoesStaysClearOfTheBarBelow() {
        for form in [nil] + Band.Form.allCases.filter({ $0 != .needsYou }).map(Optional.some) {
            for step in 0..<400 {
                for piece in MenuBarIcon.pieces(MenuBarIcon.Look(form, count: 0.5), at: Double(step) * 0.05, level: 1) {
                    #expect(piece.spots.allSatisfy { $0.y < MenuBarIcon.countBar.minY - 0.6 }, "\(String(describing: form)) \(step)")
                }
            }
        }
    }

    @Test func sheIsWhiteOnHerColourOnALightAndADarkMenuBar() throws {
        for form in [nil] + Band.Form.allCases.map(Optional.some) {
            let look = MenuBarIcon.Look(form, isFilled: true, count: 0.5)
            #expect(try pixels(look, at: 0.4, isDark: true) == pixels(look, at: 0.4), "\(String(describing: form))")
        }
    }

    @Test func theMenuRepeatsWhatThePillWouldSay() {
        for pill in [Pill(.thinking, "Thinking"), Pill(hearing: LiveText()), .typing] { #expect(MenuHead(pill: pill, accentHex: "#D73B23") == nil) }
        for pill in [Pill(.acting, "Opening Safari"), Pill(.speaking, "Done"), Pill(asking: Self.message), AppModel.Problem.shortcutTaken.pill] {
            #expect(MenuHead(pill: pill, accentHex: "#D73B23") != nil, "\(pill.text.text)")
        }
    }
}

@MainActor @Suite struct PillPlaceTests {
    private let usable = NSRect(x: 0, y: 70, width: 1512, height: 874)
    private func drawn(_ place: PillPlace, in usable: NSRect, below notch: CGFloat = 944) -> NSRect {
        PillWindow.frame(at: place, in: usable, below: notch).insetBy(dx: PillWindow.margin, dy: PillWindow.margin)
    }

    @Test func itSits10PointsFromTheEdgesItIsSetTo() {
        for place in PillPlace.allCases {
            let area = drawn(place, in: usable), name = place.name
            #expect(place.isTop ? area.maxY == usable.maxY - 10 : area.minY == usable.minY + 10, "\(name)")
            #expect(place.isTop == name.hasPrefix("Top"), "\(name)")
            let middle = name.hasSuffix("left") ? usable.minX + 10 + area.width / 2 : name.hasSuffix("right") ? usable.maxX - 10 - area.width / 2 : usable.midX
            #expect(area.midX == middle, "\(name)")
        }
    }

    @Test func withTheMenuBarHiddenItStaysBelowTheNotch() {
        let whole = NSRect(x: 0, y: 0, width: 1512, height: 982)
        for place in PillPlace.allCases where place.isTop { #expect(drawn(place, in: whole) == drawn(place, in: usable), "\(place.name)") }
    }

    @Test func onASecondDisplayItStaysOnThatDisplay() {
        let second = NSRect(x: -1920, y: 200, width: 1920, height: 1055)
        for place in PillPlace.allCases { #expect(second.contains(drawn(place, in: second, below: 1255)), "\(place.name)") }
        #expect(drawn(.top, in: second, below: 1255).midX == -960)
    }
}

@MainActor @Suite struct PillWindowTests {
    @Test func lettersTypedBeforeHerBoxHasTheCursorAreKept() async throws {
        OwnWindow.launch()
        let window = PillWindow(AppModel(try ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder))
        defer { window.update(nil) }
        window.update(.typing)
        for (letter, code) in [("h", 4), ("i", 34)] as [(String, UInt16)] {
            let key = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.panel.windowNumber,
                context: nil, characters: letter, charactersIgnoringModifiers: letter, isARepeat: false, keyCode: code))
            window.panel.sendEvent(key)
        }
        var box: NSText?
        for _ in 0..<2_000 where box == nil {
            try await Task.sleep(for: .milliseconds(20))
            box = window.panel.firstResponder as? NSText
        }
        #expect(box?.string == "hi")
    }

    @Test func onlyAPillThatWaitsForYouTakesAClickAndOnlyWhereItIsDrawn() async throws {
        OwnWindow.launch()
        let model = AppModel(try ProfileStore(builtIn: builtIn), in: OwnData.temporary.folder), saved = model.preferences.values
        defer { model.preferences.values = saved }
        model.preferences.values.isMenuBarOnly = false
        let window = PillWindow(model)
        window.update(Pill(.thinking, "Thinking"))
        let whole = window.panel.frame
        let message = Question("Send this to Amy in Messages?", detail: "Running late.", yes: "Send", no: "Don’t send")
        let erase = Question("Delete “Taxes”?", yes: "Delete", no: "Keep it", needsHand: true)
        let waiting: [Pill?] = [
            Pill(asking: message), Pill(asking: erase, number: 1, answerBy: .now + 20), .typing,
        ] + [Pill.Button.allow, .retry, .unmute, .connect, .changeKey, .addCredit, .aiSettings, .otherShortcut, .raiseLimit, .download, .dismiss].map { Optional(Pill(.problem, "Fix me", button: $0)) }
        let passing: [Pill?] = [
            Pill(hearing: LiveText()), Pill(hearing: LiveText(settled: ["Search", "for"], changing: ["trains"])), Pill(.thinking, "Thinking"),
            Pill(.acting, "Opening Safari"), Pill(.paused, "Paused. Say “continue”"),
            Pill(.speaking, "You have two meetings left."), Pill(.acting, "Downloading my ears and voice", fraction: 0.4),
            Pill(.speaking, "Today’s limit is now 200,000 tokens. Ask me again."), Pill(.thinking, "Getting ready"), nil,
        ]
        for (pill, takesClicks) in waiting.map({ ($0, true) }) + passing.map({ ($0, false) }) + [(Pill.typing, true), (nil, false)] {
            window.update(pill)
            let content = try #require(window.panel.contentView?.subviews.first)
            #expect(window.panel.convertToScreen(content.frame) == whole, "What it draws stays in place while the window around it changes size")
            for _ in 0..<2_000 where takesClicks && window.panel.ignoresMouseEvents { try await Task.sleep(for: .milliseconds(20)) }
            let name = pill.map { "\($0.form) \($0.text.text) \(String(describing: $0.button))" } ?? "hidden"
            #expect(window.panel.ignoresMouseEvents == !takesClicks, "\(name)")
            let size = window.panel.frame.size
            #expect(takesClicks ? size.width < 560 && size.height < 460 : size == NSSize(width: 560, height: 460), "\(name) \(size)")
        }
        for place in PillPlace.allCases {
            model.preferences.values.pillPlace = place
            window.update(Pill(.problem, "Fix me", button: .dismiss))
            let screen = try #require(NSScreen.main).visibleFrame, expected = PillWindow.frame(at: place, in: screen, below: screen.maxY).insetBy(dx: PillWindow.margin, dy: PillWindow.margin)
            func isAtItsEdge() -> Bool {
                let drawn = window.panel.frame
                let across = place.alignment.horizontal == .leading ? drawn.minX - expected.minX : place.alignment.horizontal == .trailing ? drawn.maxX - expected.maxX : drawn.midX - expected.midX
                return abs(across) <= 1 && abs(place.isTop ? drawn.maxY - expected.maxY : drawn.minY - expected.minY) <= 1
            }
            for _ in 0..<2_000 where !isAtItsEdge() { try await Task.sleep(for: .milliseconds(20)) }
            #expect(isAtItsEdge(), "\(place.name) \(window.panel.frame)")
        }
        window.update(Pill(.speaking, "Done."))
        window.panel.ignoresMouseEvents = false
        #expect(window.panel.ignoresMouseEvents, "Nothing else makes it take clicks while it doesn't wait for you")
    }
}

@Suite struct RibbonTests {
    private func crossings(at seconds: Double) -> [Double] {
        let top = Ribbon.points(at: seconds, count: 2_000).prefix(1_000)
        return zip(top, top.dropFirst()).compactMap { a, b in
            a.y.sign == b.y.sign ? nil : a.x + (b.x - a.x) * a.y / (a.y - b.y)
        }
    }

    private func apart(_ a: [Ribbon.Point], _ b: [Ribbon.Point]) -> Double {
        zip(a, b).map { max(abs($0.y - $1.y), abs($0.front - $1.front)) }.max() ?? .infinity
    }

    @Test func itsCrossingsTravelLeftAsInTheFilm() {
        for start in [0.0, 0.37, 5.9] {
            let before = crossings(at: start), after = crossings(at: start + 0.05)
            let moves = before.filter { $0 > -0.8 }.compactMap { from in after.filter { $0 < from }.max().map { from - $0 } }
            #expect(!moves.isEmpty)
            #expect(moves.allSatisfy { abs($0 - 0.0666) < 0.006 })
        }
    }

    @Test func itLooksTheSameEveryHalfTurnAndRepeatsEveryTurn() {
        for start in [0.0, 0.21, 7.3] {
            let now = Ribbon.points(at: start, count: 240)
            let turned = Ribbon.points(at: start + Ribbon.turn, count: 240)
            let half = Ribbon.points(at: start + Ribbon.turn / 2, count: 240)
            let mirrored = now.indices.map { half[(240 - $0) % 240] }
            #expect(apart(now, turned) < 1e-9)
            #expect(apart(now, mirrored) < 1e-9)
        }
    }

    @Test func itDimsOnceEveryHalfTurn() {
        #expect(Ribbon.fade == Ribbon.turn / 2)
        let lights = (0..<600).map { Ribbon.light(at: 3 + Double($0) / 1_000, floor: 0.02) }
        #expect(abs((lights.min() ?? 1) - 0.02) < 0.005)
        #expect(abs((lights.max() ?? 0) - 1) < 0.005)
        let drift = (0..<50).map { i in
            let seconds = Double(i) * 0.13
            return abs(Ribbon.light(at: seconds, floor: 0.33) - Ribbon.light(at: seconds + Ribbon.fade, floor: 0.33))
        }
        #expect((drift.max() ?? 1) < 1e-9)
        #expect(lights.allSatisfy { $0 >= 0.02 - 1e-9 })
    }

    @Test func heldStillItShowsItsBrightestMoment() {
        let area = CGRect(x: 0, y: 0, width: 160, height: 72), look = Ribbon.Look(thin: 1, thick: 3.5)
        #expect(abs(Ribbon.light(at: Ribbon.brightest, floor: 0.02) - 1) < 1e-9)
        let still = Ribbon.shapes(at: nil, in: area, look: look), brightest = Ribbon.shapes(at: Ribbon.brightest, in: area, look: look)
        #expect(still.map(\.level) == brightest.map(\.level))
        #expect(still.map(\.path.boundingRect) == brightest.map(\.path.boundingRect))
        for seconds in stride(from: 0.0, to: Ribbon.turn, by: 0.05) {
            let total = Ribbon.shapes(at: seconds, in: area, look: look).map(\.level).reduce(0, +)
            #expect(total <= still.map(\.level).reduce(0, +) + 1e-9)
        }
    }

    @Test func itStaysInsideItsArea() {
        let places = [
            (CGRect(x: 2, y: 0, width: 64, height: 30), Ribbon.Look(thin: 1.3, thick: 2.6, floor: 0.33)),
            (CGRect(x: 0, y: 0, width: 169, height: 72), Ribbon.Look(thin: 1.04, thick: 3.46, glow: 160.0 / 185)),
            (CGRect(x: 0.6, y: 0, width: 22.8, height: 18), Ribbon.Look(thin: 0.8, thick: 1, tall: 1.9)),
            (CGRect(x: 0, y: 0, width: 46, height: 24), Ribbon.Look(thin: 1, thick: 2.4, tall: 1.35)),
        ]
        for (area, look) in places {
            for seconds in [nil, 0, 0.31, 0.9, 41.7] as [Double?] {
                let shapes = Ribbon.shapes(at: seconds, in: area, look: look)
                #expect(!shapes.isEmpty)
                let room = area.insetBy(dx: -0.01, dy: -0.01)
                #expect(shapes.allSatisfy { room.contains($0.path.boundingRect) })
                #expect(shapes.allSatisfy { $0.level > 0 && $0.level <= 1 })
            }
        }
        #expect(Ribbon.shapes(at: 0, in: .zero, look: Ribbon.Look(thin: 1, thick: 2)).isEmpty)
    }
}

@Suite struct BandTests {
    private let pill = CGRect(origin: .zero, size: Band.size)

    private func shapes(_ form: Band.Form, at seconds: Double?, level: Double = Band.stillLevel, in area: CGRect) -> [Ribbon.Shape] {
        LineShape(Band.pieces(form, at: seconds, level: level, in: area)).outlines
    }

    private struct Drawing {
        let form: Band.Form?
        var size: CGSize { form == nil ? CGSize(width: 250, height: 108) : CGSize(width: 204, height: 90) }
        var name: String { form.map { "\($0)" } ?? "at rest" }

        func shape(_ seconds: Double) -> LineShape {
            let area = CGRect(origin: .zero, size: size), look = Ribbon.Look(thin: 1.6, thick: 5.2, glow: 0.43)
            return form.map { LineShape(Band.pieces($0, at: seconds, in: area)) }
                ?? LineShape([Band.Piece(spots: Ribbon.spots(at: seconds, in: area, look: look), isClosed: true)], glow: look.glow)
        }

        static let all = Band.Form.allCases.map { Drawing(form: $0) } + [Drawing(form: nil)]
    }

    @Test func everyEndAndTipIsRoundAtEveryMoment() {
        for drawing in Drawing.all {
            for step in 0..<120 {
                let shape = drawing.shape(Double(step) * 0.031)
                for piece in shape.pieces {
                    let drawn = Ribbon.outlines(piece.spots, isClosed: piece.isClosed).map(\.path)
                    for end in piece.isClosed ? [piece.spots[0], piece.spots[piece.spots.count / 2]] : [piece.spots[0], piece.spots[piece.spots.count - 1]] {
                        let isRound = (0..<16).allSatisfy { turn in
                            let angle = Double(turn) * .pi / 8, reach = end.width * 0.45, point = CGPoint(x: end.x + reach * cos(angle), y: end.y + reach * sin(angle))
                            return drawn.contains { $0.contains(point) }
                        }
                        #expect(isRound, "\(drawing.name) at \(Double(step) * 0.031) s, near \(end.x), \(end.y)")
                    }
                }
            }
        }
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func theGraphicsChipDrawsWhatAPictureShows() throws {
        let gpu = try #require(LineGPU.make()), scale = 2.0
        for drawing in Drawing.all {
            for seconds in [0.2, 0.75, 1.3] {
                let shape = drawing.shape(seconds), width = Int(drawing.size.width * scale), height = Int(drawing.size.height * scale)
                let space = try #require(CGColorSpace(name: CGColorSpace.sRGB)), info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                let cg = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: info))
                cg.translateBy(x: 0, y: Double(height))
                cg.scaleBy(x: scale, y: -scale)
                Ribbon.paint(shape.outlines, in: cg, ink: CGColor(gray: 1, alpha: 1), ground: nil)
                let picture = UnsafeRawBufferPointer(start: cg.data, count: width * height * 4)
                let how = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
                (how.usage, how.storageMode) = (.renderTarget, .shared)
                let texture = try #require(gpu.device.makeTexture(descriptor: how)), work = try #require(gpu.draw(shape, ink: SIMD4(repeating: 1), scale: scale, on: texture, LinePages()))
                work.commit()
                work.waitUntilCompleted()
                var drawn = [UInt8](repeating: 0, count: width * height * 4)
                texture.getBytes(&drawn, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
                let apart = (0..<width * height).map { abs(Int(drawn[$0 * 4 + 3]) - Int(picture[$0 * 4 + 3])) }, far = apart.count { $0 > 48 }
                #expect(drawn.contains { $0 > 100 }, "\(drawing.name) at \(seconds) s is empty")
                #expect(Double(far) < 0.002 * Double(apart.count), "\(drawing.name) at \(seconds) s: \(far) of \(apart.count) pixels differ, the worst by \(apart.max() ?? 0)")
            }
        }
    }

    private func same(_ a: [Ribbon.Shape], _ b: [Ribbon.Shape]) -> Bool {
        a.map(\.path) == b.map(\.path) && a.map(\.level) == b.map(\.level)
    }

    private func box(_ shapes: [Ribbon.Shape]) -> CGRect { shapes.map(\.path.boundingRect).reduce(CGRect.null) { $0.union($1) } }

    @Test func everyStateStaysInsideItsArea() {
        let areas = [pill, CGRect(x: 10, y: 5, width: 136, height: 60), CGRect(x: 0, y: 0, width: 46, height: 24)]
        for form in Band.Form.allCases {
            for area in areas {
                for seconds in [nil, 0, 0.31, 0.9, 2.2, 41.7] as [Double?] {
                    for level in [0, 0.5, 1.0] {
                        let shapes = shapes(form, at: seconds, level: level, in: area), room = area.insetBy(dx: -0.01, dy: -0.01)
                        #expect(!shapes.isEmpty, "\(form)")
                        #expect(shapes.allSatisfy { room.contains($0.path.boundingRect) }, "\(form) in \(area) at \(String(describing: seconds))")
                        #expect(shapes.allSatisfy { $0.level > 0 && $0.level <= 1 })
                    }
                }
            }
        }
        #expect(shapes(.speaking, at: 0, in: .zero).isEmpty)
    }

    @Test func everyStateIsCentredOnTheMiddleOverItsWholeMotion() {
        for form in Band.Form.allCases {
            var top = Double.infinity, bottom = -Double.infinity
            for step in 0...240 {
                let seconds = Double(step) * 0.05, level = 0.55 + 0.3 * sin(seconds * 2.1) * sin(seconds * 0.7)
                let extent = box(shapes(form, at: seconds, level: level, in: pill))
                (top, bottom) = (min(top, extent.minY), max(bottom, extent.maxY))
            }
            #expect(abs((top + bottom) / 2 - Band.size.height / 2) <= 0.5, "\(form) spans \(top) to \(bottom)")
        }
    }

    @Test func everyStateMoves() {
        for form in Band.Form.allCases {
            #expect(!same(shapes(form, at: 0.2, in: pill), shapes(form, at: 1.1, in: pill)), "\(form)")
        }
    }

    @Test func heldStillEachStateKeepsOnePoseAtItsBrightest() {
        for form in Band.Form.allCases {
            let still = shapes(form, at: nil, in: pill)
            #expect(same(still, shapes(form, at: nil, level: 0.05, in: pill)), "\(form)")
            #expect(same(still, shapes(form, at: nil, level: 0.95, in: pill)), "\(form)")
        }
        #expect(same(shapes(.paused, at: nil, in: pill), shapes(.paused, at: Band.pausedBreathSeconds / 2, in: pill)))
        #expect(same(shapes(.problem, at: nil, in: pill), shapes(.problem, at: Band.problemPulseSeconds / 2, in: pill)))
        #expect(same(shapes(.muted, at: nil, in: pill), shapes(.muted, at: 0, in: pill)))
        let pausedLevels = (0..<40).flatMap { shapes(.paused, at: Double($0) * 0.1, in: pill).map(\.level) }
        #expect((pausedLevels.max() ?? 0) <= (shapes(.paused, at: nil, in: pill).map(\.level).max() ?? 0))
    }

    @Test func listeningGrowsAndBrightensWithHerVoice() {
        for seconds in [0.4, 1.3, 7.9] {
            let quiet = shapes(.listening, at: seconds, level: 0.1, in: pill), loud = shapes(.listening, at: seconds, level: 0.9, in: pill)
            #expect(box(loud).height > box(quiet).height)
            #expect((loud.map(\.level).max() ?? 0) >= (quiet.map(\.level).max() ?? 0))
            #expect(same(shapes(.listening, at: seconds, level: 7, in: pill), shapes(.listening, at: seconds, level: 1, in: pill)))
            #expect(same(shapes(.listening, at: seconds, level: -3, in: pill), shapes(.listening, at: seconds, level: 0, in: pill)))
        }
    }
}
