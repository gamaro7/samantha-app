import Foundation
import SamanthaCore
import SamanthaSpeech
import SamanthaTesting
import Testing

@testable import SamanthaApp

actor PaperSound: SoundEngine {
    nonisolated let frames: AsyncStream<AudioEngine.Frame>, changes = AsyncStream<AudioEngine.Change> { $0.finish() }
    nonisolated let send: AsyncStream<AudioEngine.Frame>.Continuation
    private(set) var listens: [Bool] = []
    let microphoneName: String? = "Built-in", cancelsEcho = true
    private let pause: Duration

    init(pause: Duration = .zero) {
        self.pause = pause
        (frames, send) = AsyncStream.makeStream()
    }

    func start(listening: Bool, on chosen: AudioEngine.Chosen) async throws {
        try await Task.sleep(for: pause)
        listens.append(listening)
    }
    func stop() { listens.append(false) }
    func watch() {}
    func play(_ samples: [Float], played: @escaping @Sendable () -> Void) { played() }
    func hold(_ on: Bool) {}
    func silence() {}
}

actor PaperEars: SpeechEars {
    nonisolated let events: AsyncStream<HearingEvent>
    private nonisolated let send: AsyncStream<HearingEvent>.Continuation
    private(set) var resets = 0, heard: [AudioEngine.Frame] = []

    init() { (events, send) = AsyncStream.makeStream() }

    nonisolated func say(_ text: String) {
        send.yield(.started)
        send.yield(.finished(text, lastSound: .now))
    }
    func hear(_ frame: AudioEngine.Frame) { heard.append(frame) }
    func reset() { resets += 1 }
    func keepOpen(_ on: Bool) {}
    func attend(_ attention: Attention) {}
    func startOver() {}
    func finishNow() {}
}

@MainActor final class Room {
    let model: AppModel, mac = PaperMac(), sound: PaperSound, ears = PaperEars()

    init(isMuted: Bool = false, wakesByName: Bool = true, hasCover: Bool = true, pause: Duration = .zero) async throws {
        sound = PaperSound(pause: pause)
        let preferences = Preferences(PaperDefaults())
        (preferences.values.keepsMacAwake, preferences.values.hasChimes, preferences.values.remembers, preferences.values.historyDays) = (false, false, false, 0)
        (preferences.values.wakesByName, preferences.values.hasCover, preferences.values.hasFace) = (wakesByName, hasCover, false)
        model = AppModel(try ProfileStore(builtIn: BuiltInProfiles.folder), preferences, own: .temporary, cover: mac.keeper, audio: sound)
        await model.begin(hearingWith: ears, .failure(VoiceFailure("no voice here")))
        model.recheckPermissions(Set(Permission.allCases))
        model.setMuted(isMuted)
    }

    func isOpen(_ wanted: Bool) async -> Bool {
        func isRight() async -> Bool { await sound.listens.last == wanted && model.isMicrophoneOn == wanted }
        for _ in 0..<1_000 where await !isRight() { try? await Task.sleep(for: .milliseconds(2)) }
        try? await Task.sleep(for: .milliseconds(20))
        return await isRight()
    }

    func arrives() { model.remote.phoneChanged("Phone") }
    func leaves() {
        model.remote.phoneChanged(nil)
        model.phoneInCharge(false)
    }
    func locks() {
        mac.isLocked = true
        model.recheckLock()
    }
    func unlocks() {
        mac.isLocked = false
        model.recheckLock()
    }
    func isTouched() async {
        model.leaveCover("Someone touched this Mac, so it locked.")
        _ = await mac.becomes { $0.isLocked && !$0.keeper.isUp }
    }
}

@MainActor @Suite struct MicrophoneTests {
    typealias Step = @MainActor (Room) async throws -> Void

    private static let ways: [(String, [Step])] = [
        ("a visit without the cover", [{ $0.arrives() }]),
        ("a visit", [{ $0.arrives(); $0.model.phoneInCharge(true) }, { $0.leaves() }, { await $0.isTouched() }]),
        ("a visit that takes over a covered Mac", [{ try $0.model.coverScreens() }, { $0.arrives(); $0.model.phoneInCharge(true) }, { $0.leaves() }, { await $0.isTouched() }]),
        ("a cover asked for", [{ try $0.model.coverScreens() }, { await $0.isTouched() }]),
        ("a cover behind which macOS locks", [{ try $0.model.coverScreens() }, { $0.locks() }]),
        ("a lock asked for", [{ try await $0.model.lockMac(); $0.model.recheckLock() }]),
        ("a lock by macOS", [{ $0.locks() }]),
        ("a device that unlocks", [{ $0.locks() }, { $0.arrives(); $0.model.phoneInCharge(true) }, { $0.unlocks() }, { $0.leaves() }, { await $0.isTouched() }]),
    ]

    @Test(arguments: [(false, true), (true, true), (false, false), (true, false)])
    func theMacsMicrophoneIsOpenOnlyWhileTheUserCouldBeThere(_ isMuted: Bool, _ wakesByName: Bool) async throws {
        for (way, steps) in Self.ways {
            let room = try await Room(isMuted: isMuted, wakesByName: wakesByName), isOn = !isMuted && wakesByName
            #expect(await room.isOpen(isOn), "before \(way)")
            for (number, step) in steps.enumerated() {
                try await step(room)
                #expect(await room.isOpen(false), "\(way), step \(number)")
            }
            room.model.remote.phoneChanged(nil)
            room.unlocks()
            #expect(await room.isOpen(isOn), "after \(way)")
            #expect(room.model.isMuted == isMuted && room.model.problem == nil && room.model.lostDevice == nil, "\(way)")
        }
    }

    @Test func withTheCoverOffAVisitClosesItUntilTheMacIsUnlocked() async throws {
        let room = try await Room(hasCover: false)
        room.arrives()
        room.model.phoneInCharge(true)
        #expect(await room.isOpen(false) && !room.mac.keeper.hidesScreens)
        room.leaves()
        #expect(await room.mac.becomes { $0.isLocked })
        #expect(await room.isOpen(false))
        room.unlocks()
        #expect(await room.isOpen(true))
    }

    @Test func aNoticeThatComesLateChangesNothing() async throws {
        let room = try await Room()
        #expect(await room.isOpen(true))
        room.model.talk()
        for _ in 0..<500 where room.model.status.state != .listening { try? await Task.sleep(for: .milliseconds(2)) }
        let starts = await room.sound.listens.count
        room.model.recheckLock()
        #expect(await room.isOpen(true))
        #expect(await room.sound.listens.count == starts && room.model.status.state == .listening)
    }

    @Test func aMissingMicrophoneIsToldOnceTheMacIsUnlocked() async throws {
        let room = try await Room(), own = SoundDevice(uid: "mac", name: "Built-in"), headset = SoundDevice(uid: "headset", name: "AirPods Pro")
        func connect(_ microphones: [SoundDevice]) async {
            await room.model.changed(.devices(SoundDevices(microphones: .init(macs: own, all: microphones), speakers: .init(macs: own, all: [own]))))
        }
        await connect([own, headset])
        room.model.choose(headset, as: .microphone)
        room.locks()
        await connect([own])
        var told: [AppModel.Problem?] = []
        follow { told.append(room.model.lostDevice) }
        room.unlocks()
        for _ in 0..<500 where told.count < 2 { try? await Task.sleep(for: .milliseconds(2)) }
        #expect(told == [nil, .notConnected(.microphone, "AirPods Pro")])
    }

    @Test func aVisitIsNoMute() async throws {
        let room = try await Room()
        #expect(await room.isOpen(true))
        room.arrives()
        room.model.phoneInCharge(true)
        #expect(await room.isOpen(false))
        room.model.remote.talks(true)
        for _ in 0..<500 where room.model.status.state != .listening { try? await Task.sleep(for: .milliseconds(2)) }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(room.model.status.state == .listening && !room.model.status.isMuted && room.model.status.hears)
        room.model.remote.talks(false)
        room.leaves()
        #expect(await room.mac.becomes { _ in room.model.status.state == .asleep }, "Nobody can reach her under the cover")
        #expect(!room.model.status.isMuted && !room.model.isMuted)
    }

    @Test func aSentenceFromTheDeviceIsHeardWholeWhileTheMicrophoneCloses() async throws {
        let room = try await Room()
        #expect(await room.isOpen(true))
        room.arrives()
        room.model.remote.talks(true)
        let resets = await room.ears.resets, frame = [Float](repeating: 0.5, count: VoiceDetector.frameSamples)
        for number in 0..<40 {
            room.model.remote.heard(frame, 16_000)
            if number == 10 { room.model.phoneInCharge(true) }
            if number == 20 { room.locks() }
            if number == 30 { room.unlocks() }
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(await room.isOpen(false))
        let (heard, again) = await (room.ears.heard.count, room.ears.resets)
        #expect(heard == 40 && again == resets)
    }

    @Test func aSentenceInTheRoomWhileTheMacIsLockedOrCoveredIsNoRequest() async throws {
        let ways: [(String, Step)] = [("locked", { $0.locks() }), ("covered", { try $0.model.coverScreens() }), ("used from a device", { $0.arrives() })]
        for (way, closes) in ways {
            let room = try await Room()
            #expect(await room.isOpen(true))
            try await closes(room)
            #expect(await room.isOpen(false))
            room.ears.say("Hey Samantha, scroll down")
            try await Task.sleep(for: .milliseconds(100))
            #expect(room.model.status.state == .asleep && room.model.status.heard == LiveText(), "\(way)")
        }
    }

    @Test func fastChangesEndInTheRightState() async throws {
        for seed in 0..<12 {
            let room = try await Room(pause: .milliseconds(1)), changes: [Step] = [{ $0.arrives() }, { $0.leaves() }, { $0.locks() }, { $0.unlocks() }, { $0.model.setMuted(true) }, { $0.model.setMuted(false) }]
            for number in 0..<60 {
                try await changes[(seed * 7 + number * number * 5 + number) % changes.count](room)
                if number % 7 == 0 { try await Task.sleep(for: .milliseconds(1)) }
            }
            let ends = seed % 4
            if ends != 0 { room.leaves() } else { room.arrives() }
            if ends != 1 { room.unlocks() } else { room.locks() }
            room.model.setMuted(ends == 2)
            #expect(await room.isOpen(ends == 3), "\(seed)")
        }
    }

    @Test func theShortcutOpensTypingWhileADeviceUsesTheMac() async throws {
        let room = try await Room()
        #expect(await room.isOpen(true))
        room.arrives()
        room.model.shortcut(.talk)
        #expect(room.model.isTyping)
        #expect(await room.isOpen(false))
    }
}
