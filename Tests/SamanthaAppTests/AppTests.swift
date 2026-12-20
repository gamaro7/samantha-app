import Foundation
import SamanthaControl
import SamanthaCore
import SamanthaSession
import SamanthaTesting
import Testing

@testable import SamanthaApp

private struct Folder: ~Copyable {
    let url = FileManager.default.temporaryDirectory.appending(path: "samantha test \(UUID().uuidString)", directoryHint: .isDirectory)
    deinit { try? FileManager.default.removeItem(at: url) }
}

private let builtIn = BuiltInProfiles.folder

@MainActor @Suite struct PreferencesTests {
    private func read(_ text: String) -> Preferences.Values? { Preferences.read(Data(text.utf8)) }

    @Test func nothingIsLost() throws {
        var values = Preferences.Values()
        (values.shortcut, values.minutesAwake, values.historyDays, values.remembers, values.writesIn) = (.controlOptionCommand, 30, 365, false, "Cursor")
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

    private func forget() { for key in ["profile", "preferences"] { settings.removeObject(forKey: key) } }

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

    @Test func everyLaunchListensForHerNameAgain() {
        AppModel(try! ProfileStore(builtIn: builtIn)).setMuted(true)
        #expect(!AppModel(try! ProfileStore(builtIn: builtIn)).isMuted)
    }

    @Test func aPermissionTurnedOffIsAskedForUntilItIsBack() {
        let model = AppModel(try! ProfileStore(builtIn: builtIn)), all = Set(Permission.allCases)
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

    @Test func nothingIsAskedForWhileSettingUpOrOverAnotherProblem() {
        let model = AppModel(try! ProfileStore(builtIn: builtIn))
        model.isSettingUp = true
        model.recheckPermissions([.microphone])
        #expect(model.missing == .accessibility && model.problem == nil)
        model.isSettingUp = false
        model.problem = .shortcutTaken
        model.recheckPermissions(Set(Permission.allCases))
        #expect(model.problem == .shortcutTaken)
    }

    @Test func everyStepIsRefusedWhileAPermissionIsMissing() async {
        let hands = GuardedHands(computer: Computer(isAssistant: { _ in false }), missing: { .accessibility })
        let request = UserRequest("scroll down"), refusal = "Allow Accessibility in System Settings first."
        for outcome in [await hands.perform(.scroll(.down, .normal), for: request), await hands.perform(.click(x: 10, y: 10, .left), for: request)] {
            guard case .problem(let said) = outcome else { Issue.record("\(outcome) wasn't refused"); continue }
            #expect(said == refusal)
        }
        await #expect(throws: Problem(refusal)) { try await hands.look() }
        await #expect(throws: Problem(refusal)) { try await hands.photograph(longEdge: 1600) }
    }

    @Test func nothingHeardGoesToHerWhileAPhraseIsTried() {
        let model = AppModel(try! ProfileStore(builtIn: builtIn)), phrase = HearingEvent.finished("Hey Friday", lastSound: .now)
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
        #expect(Pill(status, isSlow: false) == Pill(.thinking, "Thinking", button: .stop))
        (status.state, status.doing, status.steps) = (.acting, "Opening Safari", ["Opening Safari"])
        #expect(Pill(status, isSlow: false) == Pill(.acting, "Opening Safari", button: .stop))
        status.state = .thinking
        #expect(Pill(status, isSlow: false) == Pill(.acting, "Opening Safari", button: .stop), "No going back to Thinking between steps")
        (status.state, status.doing, status.steps) = (.acting, "Typing in the search field", ["Opening Safari", "Typing in the search field"])
        #expect(Pill(status, isSlow: false)?.detail == "Step 2")
        status.state = .thinking
        #expect(Pill(status, isSlow: false)?.detail == "Step 2")
        #expect(Pill(status, isSlow: true)?.detail == "Still waiting")
        status.doing = "Paused while you use the Mac"
        #expect(Pill(status, isSlow: false)?.text.text == "Typing in the search field", "Going on after a pause shows the step, not the pause")
    }
}

@MainActor @Suite struct PillPlaceTests {
    @Test func itHangs26PointsBelowTheMenuBarInTheMiddle() {
        let usable = NSRect(x: 0, y: 0, width: 1512, height: 944)
        let frame = PillWindow.frame(in: usable, below: 944)
        #expect(frame.maxY - PillWindow.margin == 944 - 26)
        #expect(frame.midX == usable.midX)
    }

    @Test func withTheMenuBarHiddenItStaysBelowTheNotch() {
        let frame = PillWindow.frame(in: NSRect(x: 0, y: 0, width: 1512, height: 982), below: 944)
        #expect(frame.maxY - PillWindow.margin == 944 - 26)
    }

    @Test func onASecondDisplayItStaysOnThatDisplay() {
        let usable = NSRect(x: -1920, y: 200, width: 1920, height: 1055)
        let frame = PillWindow.frame(in: usable, below: 1255)
        #expect(frame.midX == -960)
        #expect(frame.maxY - PillWindow.margin == 1255 - 26)
        #expect(usable.contains(frame))
    }
}
