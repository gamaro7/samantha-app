import AppKit
import Foundation
import SamanthaCore
import SamanthaRemote
import SamanthaSpeech
import SamanthaTesting
import Synchronization
import Testing

@testable import SamanthaApp

@MainActor @Suite struct SoundChoiceTests {
    private static let builtInMicrophone = SoundDevice(uid: "mac-in", name: "Built-in Microphone"), builtInSpeakers = SoundDevice(uid: "mac-out", name: "Built-in Speakers")
    private static let headsetMicrophone = SoundDevice(uid: "headset-in", name: "AirPods Pro"), headsetSpeaker = SoundDevice(uid: "headset-out", name: "AirPods Pro")
    private static let livingRoom = SoundDevice(uid: "living-room", name: "Living Room")
    private static let both = "Same as the Mac"

    private let model: AppModel

    init() throws {
        let name = "samantha test \(UUID().uuidString)", store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        model = AppModel(try ProfileStore(builtIn: BuiltInProfiles.folder), Preferences(store))
        if model.isMuted { model.setMuted(false) }
        model.recheckPermissions(Set(Permission.allCases))
    }

    private func connect(_ microphones: [SoundDevice], _ speakers: [SoundDevice]) async {
        await model.changed(.devices(SoundDevices(
            microphones: .init(macs: Self.builtInMicrophone, all: [Self.builtInMicrophone] + microphones), speakers: .init(macs: Self.builtInSpeakers, all: [Self.builtInSpeakers] + speakers))))
    }

    private func connectAll() async { await connect([Self.headsetMicrophone], [Self.headsetSpeaker, Self.livingRoom]) }

    private func row(_ use: SoundUse) async throws -> SettingRow { try #require(await model.settingRows().first { $0.shown.id == "Voice/\(use.rawValue)" }) }
    private func shown() async throws -> (microphone: PhoneSetting, speaker: PhoneSetting) { (try await row(.microphone).shown, try await row(.speaker).shown) }
    private func pick(_ choice: String, _ use: SoundUse) async throws { #expect(try await row(use).set?(choice) == nil) }

    @Test func bothStartAsTheMacsOwnAndTakeWhatIsConnected() async throws {
        await connectAll()
        #expect(model.preferences.values.sound == .init())
        let start = try await shown()
        #expect(start.microphone.value == "\(Self.both) (Built-in Microphone)" && start.speaker.value == "\(Self.both) (Built-in Speakers)")
        #expect(start.microphone.options == ["\(Self.both) (Built-in Microphone)", "Built-in Microphone", "AirPods Pro"])
        #expect(start.speaker.options == ["\(Self.both) (Built-in Speakers)", "Built-in Speakers", "AirPods Pro", "Living Room"])
        try await pick("AirPods Pro", .microphone)
        try await pick("Living Room", .speaker)
        #expect(model.preferences.values.sound == .init(microphone: "headset-in", speaker: "living-room"))
        let chosen = try await shown()
        #expect(chosen.microphone.value == "AirPods Pro" && chosen.microphone.note == nil && chosen.speaker.value == "Living Room" && model.lostDevice == nil)
        try await pick("\(Self.both) (Built-in Speakers)", .speaker)
        #expect(model.preferences.values.sound == .init(microphone: "headset-in"))
    }

    @Test func theChoiceIsKeptWithItsNameAndFollowsANewName() async throws {
        let name = "samantha test \(UUID().uuidString)", store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        let first = Preferences(store)
        #expect(first.values.microphone == nil && first.values.speaker == nil)
        first.values.microphone = ChosenDevice(device: Self.headsetMicrophone)
        #expect(Preferences(store).values.microphone?.device == Self.headsetMicrophone && Preferences(store).values.speaker == nil)
        await connectAll()
        model.choose(Self.headsetMicrophone, as: .microphone)
        await connect([SoundDevice(uid: "headset-in", name: "Amy’s AirPods")], [])
        #expect(model.preferences.values.microphone?.device.name == "Amy’s AirPods" && model.pill == nil)
        await connect([], [])
        #expect(model.pill?.text.text == "Can’t find Amy’s AirPods")
    }

    @Test func aMissingMicrophoneKeepsHerDeafUntilItIsBack() async throws {
        await connectAll()
        model.choose(Self.headsetMicrophone, as: .microphone)
        #expect(model.canHear && model.pill == nil)
        await connect([], [Self.livingRoom])
        let pill = try #require(model.floating)
        #expect(pill.text.text == "Can’t find AirPods Pro" && pill.detail == "I can’t hear you until it’s back" && pill.button == .useMacs && pill.mustShow)
        #expect(!model.canHear && model.microphone == "Microphone off" && model.preferences.values.sound.microphone == "headset-in", "She keeps to the chosen one")
        #expect(MenuBarIcon.Look(pill, isAwake: false, isMuted: false, at: .now).hasDot)
        let away = try await shown().microphone
        #expect(away.note == "Not connected, so she can’t hear you" && away.value == "AirPods Pro" && away.options?.last == "AirPods Pro")
        model.putAway(pill)
        model.forgetWhatIsOver()
        #expect(model.floating == nil && model.pill == pill, "It went back in, and the menu keeps it")
        await connectAll()
        #expect(model.canHear && model.lostDevice == nil && model.pill?.text.text == "Switched to AirPods Pro")
        #expect(try await shown().microphone.note == nil)
        model.forgetWhatIsOver()
        await connect([], [])
        #expect(model.isPutAway(pill) == false, "The next time is told again")
    }

    @Test func aMissingSpeakerTurnsHerAnswersIntoWords() async throws {
        await connectAll()
        model.choose(Self.livingRoom, as: .speaker)
        #expect(!Pill(.speaking, "Done").mustShow)
        await connect([], [])
        let pill = try #require(model.floating)
        #expect(pill.text.text == "Can’t find Living Room" && pill.detail == "My answers show as words" && pill.button == .useMacs)
        #expect(model.canHear && model.preferences.values.sound.speaker == "living-room")
        #expect(try await shown().speaker.note == "Not connected, so she answers in words")
        var answer = Pill(.speaking, "Done")
        answer.isAloud = false
        #expect(answer.mustShow)
    }

    @Test func theMacsOwnAreUsedOnlyWhenAskedAndOnlyUntilTheChosenOneIsBack() async throws {
        await connectAll()
        model.choose(Self.headsetMicrophone, as: .microphone)
        model.choose(Self.headsetSpeaker, as: .speaker)
        await connect([], [Self.livingRoom])
        #expect(model.preferences.values.sound == .init(microphone: "headset-in", speaker: "headset-out"))
        model.press(.useMacs)
        #expect(model.preferences.values.sound == .init() && model.pill == nil && model.canHear, "One press covers the headset’s microphone and speaker")
        let borrowed = try await shown().microphone
        #expect(borrowed.value == "AirPods Pro" && borrowed.note == "Not connected, so she uses the Mac’s for now")
        await connect([], [])
        #expect(model.preferences.values.sound == .init(), "Another change of devices doesn’t end it")
        await connectAll()
        #expect(model.preferences.values.sound == .init(microphone: "headset-in", speaker: "headset-out") && model.pill?.text.text == "Switched to AirPods Pro")
        await connect([], [])
        #expect(model.preferences.values.sound.microphone == "headset-in" && model.lostDevice != nil, "The next time she asks again")
    }

    @Test func pressingItForOneLeavesAnotherMissingOne() async throws {
        await connectAll()
        model.choose(Self.headsetMicrophone, as: .microphone)
        model.choose(Self.livingRoom, as: .speaker)
        await connect([], [])
        #expect(model.lostDevice == .notConnected(.microphone, "AirPods Pro"))
        model.press(.useMacs)
        #expect(model.lostDevice == .notConnected(.speaker, "Living Room") && model.preferences.values.sound == .init(speaker: "living-room"))
    }

    @Test func aMissingMicrophoneIsNotToldWhileMuted() async {
        defer { model.setMuted(false) }
        await connectAll()
        model.choose(Self.headsetMicrophone, as: .microphone)
        model.setMuted(true)
        await connect([], [])
        #expect(model.lostDevice == nil)
    }

    @Test func theAIIsNeverToldTheNamesOfDevices() async throws {
        await connectAll()
        func told() async -> [String: String] { Dictionary(uniqueKeysWithValues: await model.ownSettings().filter { $0.pane == .voice && SoundUse(rawValue: $0.label) != nil }.map { ($0.label, $0.value) }) }
        #expect(await told() == ["Microphone": Self.both, "Speaker": Self.both])
        model.choose(Self.headsetMicrophone, as: .microphone)
        model.choose(Self.livingRoom, as: .speaker)
        for isThere in [true, false] {
            if !isThere { await connect([], []) }
            #expect(await told() == ["Microphone": "one the user chose", "Speaker": "one the user chose"])
            let list = OwnSetting.list(await model.ownSettings())
            for name in ["AirPods Pro", "Living Room", "Built-in"] { #expect(!list.contains(name), "\(name)") }
        }
    }

    @Test func wordsForAMissingSpeakerKeepTheirPaceUntilTheyAreStopped() async throws {
        let audio = AudioEngine(), said = Mutex([ContinuousClock.Instant]()), half = [Float](repeating: 0, count: Int(KokoroVoice.sampleRate) / 2)
        try await audio.start(listening: false, on: .init(speaker: "gone"))
        let start = ContinuousClock.now
        for _ in 0..<2 { await audio.play(half) { said.withLock { $0.append(.now) } } }
        for _ in 0..<500 where said.withLock({ $0.count }) < 2 { try await Task.sleep(for: .milliseconds(10)) }
        let times = said.withLock { $0.map { $0 - start } }
        #expect(times.count == 2 && times[0] >= .milliseconds(500) && times[1] >= .seconds(1), "\(times)")
        await audio.play(half) { said.withLock { $0.append(.now) } }
        await audio.silence()
        try await Task.sleep(for: .milliseconds(700))
        #expect(said.withLock { $0.count } == 2, "What was stopped isn’t told as said")
        await audio.stop()
    }

    @Test func twoOfTheSameNameAreToldApart() async throws {
        let second = SoundDevice(uid: "living-room-2", name: "Living Room")
        await connect([], [Self.livingRoom, second])
        #expect(try await shown().speaker.options?.suffix(2) == ["Living Room", "Living Room 2"])
        try await pick("Living Room 2", .speaker)
        #expect(model.preferences.values.sound.speaker == "living-room-2")
        #expect(try await shown().speaker.value == "Living Room 2")
    }
}
