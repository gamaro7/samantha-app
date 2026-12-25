import AVFoundation
import CoreAudio
import SamanthaCore
import SamanthaSpeech
import os

@MainActor
enum DeviceBench {
    private nonisolated static let longest = 15
    private static let rate = 16_000
    private static let hers = "It is sunny in Vienna today, with a light wind from the north, and the evening stays warm."
    private static let scenes = ["talk", "switched", "rates", "starts", "leaving", "microphone-gone", "speaker-gone", "moved"]
    private static let yours = "Samantha, stop for a moment and tell me about the trains."

    private struct Pair {
        let microphone: AudioObject, speaker: AudioObject
        var chosen: AudioEngine.Chosen { .init(microphone: microphone.uid, speaker: speaker.uid) }
        var isVirtual: Bool { microphone.isVirtual && speaker.isVirtual }
    }

    static func run(_ options: Options) async throws {
        guard await AudioEngine.askForMicrophone() else { throw BenchError("The microphone isn't allowed yet") }
        let runs = options.int("runs", 3), scene = options.string("scene", "talk"), cancelsEcho = options.string("cancel", "on") == "on", pair = try pair(options)
        guard scenes.contains(scene) else { throw BenchError("--scene has to be one of: \(scenes.joined(separator: ", "))") }
        let hers = ["talk", "switched", "moved"].contains(scene) ? try speech(hers, "Samantha") : [], yours = ["talk", "switched"].contains(scene) ? try speech(yours, "Daniel") : []
        func act() async throws -> String {
            switch scene {
            case "switched": try await hearing {
                let next = Pair(microphone: pair.speaker, speaker: pair.microphone)
                return [try await start($0, pair), try await start($0, next), try await talk($0, next, hers, yours)].joined(separator: "\n     ")
            }
            case "rates": try await tryRates(of: pair)
            case "starts": try await hearing { try await startOften($0, pair) }
            case "leaving": try await hearing { try await leave($0, for: pair) }
            case "microphone-gone": try await hearing { try await lose($0, .microphone, of: pair) }
            case "speaker-gone": try await hearing { try await lose($0, .speaker, of: pair) }
            case "moved": try await move(pair, hers, cancelsEcho: cancelsEcho)
            default: try await hearing { try await start($0, pair) + (pair.isVirtual ? "\n     " + talk($0, pair, hers, yours) : "") }
            }
        }
        print("\(scene). The Mac's own: \(names(SoundUse.allCases.map(AudioObject.macs))). Chosen: \(names([pair.microphone, pair.speaker]))")
        let usual = pair.microphone.rate
        var fine = 0
        for number in 1...runs {
            let limit = Task.detached {
                try await Task.sleep(for: .seconds(longest))
                if scene == "rates", pair.isVirtual { try? pair.microphone.setRate(usual) }
                print("  \(number): stopped after \(longest) s")
                exit(1)
            }
            defer { limit.cancel() }
            do {
                print("  \(number): \(try await act())")
                fine += 1
            } catch { print("  \(number): FAILS: \(error)") }
            try await Task.sleep(for: .seconds(1))
        }
        report("devices, \(scene)", fine == runs, "\(fine) of \(runs) runs")
    }

    private static func names(_ devices: some Sequence<AudioObject>) -> String { devices.map { $0.name ?? "nothing" }.joined(separator: ", ") }

    private static func pair(_ options: Options) throws -> Pair {
        func find(_ key: String) throws -> AudioObject {
            guard let device = AudioObject.connected.first(where: { $0.name == options.string(key, "") }) else { throw BenchError("--\(key) has to be one of: \(names(AudioObject.connected))") }
            return device
        }
        return Pair(microphone: try find("microphone"), speaker: try find("speaker"))
    }

    private static let lasting = Hearing()

    private static var own: AudioObject? { AudioObject.system.list(kAudioHardwarePropertyProcessObjectList).first { $0.value(kAudioProcessPropertyPID, or: pid_t(0)) == getpid() } }
    private static func used(_ scope: AudioObjectPropertyScope) -> [AudioObject] { own?.list(kAudioProcessPropertyDevices, in: scope) ?? [] }
    private static func staysVirtual() throws { if let real = used(kAudioObjectPropertyScopeOutput).first(where: { !$0.isVirtual }) { throw BenchError("it would be heard on \(real.name ?? "a real speaker")") } }

    private static func hearing(_ use: (Hearing) async throws -> String) async throws -> String {
        let hearing = Hearing()
        do {
            let found = try await use(hearing)
            await hearing.stop()
            return found
        } catch {
            await hearing.stop()
            throw error
        }
    }

    private static func start(_ hearing: Hearing, _ pair: Pair, on real: Pair? = nil, cancelsEcho: Bool = true) async throws -> String {
        let before = SoundDevices.now, start = ContinuousClock.now
        try await hearing.audio.start(listening: true, on: pair.chosen, cancelEcho: cancelsEcho)
        hearing.awaitSound()
        guard await until(seconds: 5, { hearing.first != nil }), let first = hearing.first else { throw BenchError("no sound came") }
        try await Task.sleep(for: .seconds(1))
        let heardOn = used(kAudioObjectPropertyScopeInput), playedOn = used(kAudioObjectPropertyScopeOutput)
        guard heardOn.contains((real ?? pair).microphone), playedOn.contains((real ?? pair).speaker) else { throw BenchError("macOS has it on \(names(heardOn)) and \(names(playedOn))") }
        guard SoundDevices.now == before else { throw BenchError("the devices to choose from changed: \(SoundDevices.now)") }
        return "ready in \(Int((first - start).milliseconds)) ms, \(await hearing.audio.inputDescription), echo \(await hearing.audio.cancelsEcho ? "" : "not ")cancelled, speaks on \(names(playedOn)), \(hearing.restarts) restarts"
    }

    private static func tryRates(of pair: Pair) async throws -> String {
        let microphone = pair.microphone, usual = microphone.rate
        guard pair.isVirtual else { throw BenchError("only a virtual microphone may change its rate") }
        await lasting.audio.stop()
        guard await until(seconds: 3, { !microphone.isInUse }) else { throw BenchError("another app uses the microphone") }
        defer { try? microphone.setRate(usual) }
        var lines: [String] = []
        for hertz in [16_000.0, 44_100, 48_000] {
            try microphone.setRate(hertz)
            try await Task.sleep(for: .milliseconds(300))
            let line = try await start(lasting, pair, cancelsEcho: false)
            _ = lasting.take()
            try await Task.sleep(for: .seconds(1))
            let heard = lasting.take().count
            guard abs(heard - rate) < rate / 10 else { throw BenchError("\(heard) samples came in a second at \(hertz) Hz, not \(rate)") }
            lines.append("\(line), \(heard) samples a second")
            await lasting.audio.stop()
        }
        return lines.joined(separator: "\n     ")
    }

    private static func startOften(_ hearing: Hearing, _ pair: Pair) async throws -> String {
        let starts = 100
        for number in 1...starts {
            try await hearing.audio.start(listening: number.isMultiple(of: 2), on: pair.chosen, cancelEcho: false)
            try staysVirtual()
            await hearing.audio.stop()
        }
        return "started \(starts) times, then \(try await start(hearing, pair, cancelsEcho: false))"
    }

    private static func leave(_ hearing: Hearing, for pair: Pair) async throws -> String {
        let rounds = 8
        for round in 1...rounds {
            func pretend(_ device: AudioObject, _ name: String) throws -> AudioObject { try PrivateDevice.make(of: device, uid: "samantha-bench-\(getpid())-\(round)-\(name)") }
            let old = Pair(microphone: try pretend(pair.microphone, "microphone"), speaker: try pretend(pair.speaker, "speaker"))
            try await hearing.audio.start(listening: true, on: old.chosen, cancelEcho: false)
            let leaving = Task.detached {
                try? await Task.sleep(for: .milliseconds(Int.random(in: 0...80)))
                for device in [old.microphone, old.speaker].shuffled() { AudioHardwareDestroyAggregateDevice(device.id) }
            }
            try await hearing.audio.start(listening: true, on: pair.chosen, cancelEcho: false)
            await leaving.value
            hearing.awaitSound()
            guard await until(seconds: 3, { hearing.first != nil }) else { throw BenchError("no sound came in round \(round)") }
            let now = Set(used(kAudioObjectPropertyScopeInput) + used(kAudioObjectPropertyScopeOutput))
            guard now == [pair.microphone, pair.speaker] else { throw BenchError("in round \(round) macOS has it on \(names(now))") }
        }
        return "heard again on the chosen devices \(rounds) of \(rounds) times"
    }

    private static func speech(_ text: String, _ voice: String) throws -> [Float] {
        let file = URL.temporaryDirectory.appending(path: "samantha-devices-\(getpid()).wav")
        defer { try? FileManager.default.removeItem(at: file) }
        return try Recordings.say(text, voice, to: file)
    }

    private static func resampled(_ samples: [Float], from: Double, to: Double) throws -> [Float] { try Resampler(from: from, to: to).convert(samples, isLast: true) }

    private static func talk(_ hearing: Hearing, _ pair: Pair, _ hers: [Float], _ yours: [Float]) async throws -> String {
        let room = try PretendRoom(microphone: pair.microphone, speaker: pair.speaker)
        defer { room.stop() }
        func record(seconds: Double) async throws -> (heard: [Float], played: [Float], entered: [Float]) {
            _ = (hearing.take(), room.take())
            let end = ContinuousClock.now + .seconds(seconds)
            while ContinuousClock.now < end {
                try staysVirtual()
                try await Task.sleep(for: .milliseconds(20))
            }
            let sound = room.take()
            return (hearing.take(), try resampled(sound.played, from: PretendRoom.rate, to: Double(rate)), try resampled(sound.entered, from: PretendRoom.rate, to: Double(rate)))
        }
        try staysVirtual()
        let played = OSAllocatedUnfairLock(initialState: ContinuousClock.Instant?.none), began = ContinuousClock.now
        await hearing.audio.play(try resampled(hers, from: Double(rate), to: KokoroVoice.sampleRate)) { played.withLock { $0 = .now } }
        let talking = try await record(seconds: 2.5)
        let sample = Array(hers[(rate / 2)..<(3 * rate / 2)]), arrived = Sound.likeness(of: talking.played, to: sample), second = rate..<(2 * rate)
        guard min(talking.entered.count, talking.heard.count) >= second.upperBound else { throw BenchError("only \(talking.heard.count) samples were heard") }
        _ = await until(seconds: 3) { played.withLock { $0 } != nil }
        room.say(try resampled(yours, from: Double(rate), to: PretendRoom.rate))
        let answered = try await record(seconds: 2.5)
        return """
            her voice arrives \(share(arrived.share)) alike after \((arrived.at - rate / 2) * 1_000 / rate) ms, and all of it is told played after \(played.withLock { $0 }.map { Int(($0 - began).milliseconds) } ?? 0) ms of \(hers.count * 1_000 / rate). \
            At the microphone she is \(decibels(talking.entered[second])), and \(decibels(talking.heard[second])) after. Your voice is heard \(share(Sound.likeness(of: answered.heard, to: Array(yours[(rate / 2)..<(2 * rate)])).share)) alike
            """
    }

    private static func share(_ value: Double) -> String { String(format: "%.0f%%", value * 100) }
    private static func decibels(_ sound: some Collection<Float>) -> String { String(format: "%.1f dB", Sound.level(sound)) }

    private static func lose(_ hearing: Hearing, _ use: SoundUse, of pair: Pair) async throws -> String {
        let real = use == .microphone ? pair.microphone : pair.speaker, uid = "samantha-bench-\(getpid())"
        let pretend = try PrivateDevice.make(of: real, uid: uid)
        let line: String
        do {
            line = try await start(hearing, use == .microphone ? Pair(microphone: pretend, speaker: pair.speaker) : Pair(microphone: pair.microphone, speaker: pretend), on: pair)
        } catch {
            AudioHardwareDestroyAggregateDevice(pretend.id)
            throw error
        }
        await hearing.audio.play([Float](repeating: 0, count: 6 * Int(KokoroVoice.sampleRate))) {}
        let gone = ContinuousClock.now
        AudioHardwareDestroyAggregateDevice(pretend.id)
        _ = await until(seconds: 3) { hearing.hasReopened(since: gone) }
        let first = hearing.told(since: gone)
        _ = hearing.take()
        try await Task.sleep(for: .milliseconds(500))
        let heard = hearing.take().count, heardOn = used(kAudioObjectPropertyScopeInput), playedOn = used(kAudioObjectPropertyScopeOutput)
        let back = ContinuousClock.now, again = try PrivateDevice.make(of: real, uid: uid)
        _ = await until(seconds: 3) { hearing.hasReopened(since: back) }
        try await Task.sleep(for: .milliseconds(200))
        let returned = hearing.told(since: back), backOn = used(use == .microphone ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput)
        await hearing.stop()
        AudioHardwareDestroyAggregateDevice(again.id)
        guard !(use == .microphone ? heardOn : playedOn).contains(.macs(use)) else { throw BenchError("she went on with \(names(heardOn)) and \(names(playedOn))") }
        guard use == .speaker || heard == 0 else { throw BenchError("heard \(heard) samples without it") }
        guard backOn.contains(real) else { throw BenchError("once it is back she is on \(names(backOn)): \(first), then \(returned)") }
        return "\(line)\n     gone: \(first). Then she is on [\(names(heardOn))] and [\(names(playedOn))], and \(heard) samples come in half a second\n     back: \(returned)"
    }

    private static var stopped: [AVAudioEngine] = []

    private static func move(_ pair: Pair, _ hers: [Float], cancelsEcho: Bool) async throws -> String {
        func level(isKept: Bool) async throws -> Double {
            let engine = AVAudioEngine(), player = AVAudioPlayerNode(), keeper = DeviceKeeper(), room = try PretendRoom(microphone: pair.speaker, speaker: pair.microphone)
            defer { room.stop() }
            let mouth = cancelsEcho ? nil : try PlainUnit(.speaker, on: pair.speaker)
            if cancelsEcho { try engine.inputNode.setVoiceProcessingEnabled(true) }
            guard let unit = mouth?.unit ?? engine.outputNode.audioUnit else { throw BenchError("there is no unit") }
            if cancelsEcho { for bus in [1, 0] { try unit.use(pair.speaker, onBus: AudioUnitElement(bus)) } }
            if isKept { try keeper.keep([.init(unit: unit, bus: 0, device: pair.speaker)]) }
            defer {
                withExtendedLifetime(mouth) { keeper.letGo() }
                engine.stop()
                stopped.append(engine)
            }
            if let mouth {
                try engine.enableManualRenderingMode(.realtime, format: mouth.prepare(), maximumFrameCount: mouth.mostFrames)
                try mouth.speak(engine.manualRenderingBlock)
            } else {
                try unit.use(pair.microphone, onBus: 0)
                let heard = engine.inputNode.outputFormat(forBus: 0), sink = RingBuffer(capacity: rate).makeSink()
                engine.attach(sink)
                engine.connect(engine.inputNode, to: sink, format: heard)
                engine.connect(engine.mainMixerNode, to: engine.outputNode, format: heard)
            }
            let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1)!
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            for _ in 0..<3 where !engine.isRunning {
                try engine.start()
                try await Task.sleep(for: .milliseconds(500))
            }
            if mouth != nil { try unit.use(pair.microphone, onBus: 0) }
            try staysVirtual()
            guard unit.device(onBus: 0) == pair.microphone else { throw BenchError("it is on \(unit.device(onBus: 0).name ?? "nothing")") }
            _ = room.take()
            player.scheduleBuffer(.mono(hers, format), at: nil, options: .loops, completionHandler: nil)
            player.play()
            try await Task.sleep(for: .seconds(1))
            try staysVirtual()
            player.stop()
            return Sound.level(room.take().played)
        }
        let free = try await level(isKept: false), kept = try await level(isKept: true)
        guard free > -60, kept < -115 else { throw BenchError("on the other device: \(free) dB left alone, \(kept) dB kept") }
        return String(format: "echo %@cancelled. On the device macOS moved her to, she is %.1f dB when nothing watches, and %.1f dB in the app", cancelsEcho ? "" : "not ", free, kept)
    }
}

private final class Hearing: Sendable {
    let audio = AudioEngine()
    private struct Heard { var samples: [Float] = [], first: ContinuousClock.Instant?, changes: [(ContinuousClock.Instant, AudioEngine.Change)] = [] }
    private let heard = OSAllocatedUnfairLock(initialState: Heard())
    private let tasks = OSAllocatedUnfairLock(initialState: [Task<Void, Never>]())

    init() {
        let hearing = Task { [audio, heard] in
            for await frame in audio.frames {
                heard.withLock {
                    if $0.first == nil { $0.first = .now }
                    $0.samples += frame.samples
                }
            }
        }
        let noticing = Task { [audio, heard] in for await change in audio.changes { heard.withLock { $0.changes.append((.now, change)) } } }
        tasks.withLock { $0 = [hearing, noticing] }
    }

    var first: ContinuousClock.Instant? { heard.withLock { $0.first } }
    func awaitSound() { heard.withLock { $0.first = nil } }
    var changes: [(ContinuousClock.Instant, AudioEngine.Change)] { heard.withLock { $0.changes } }
    var restarts: Int { changes.count { if case .restarted = $0.1 { true } else { false } } }

    func hasReopened(since start: ContinuousClock.Instant) -> Bool { changes.contains { if case .devices = $0.1 { false } else { $0.0 > start } } }

    func told(since start: ContinuousClock.Instant) -> String {
        changes.filter { $0.0 > start }.map { at, change in
            let what = if case .devices = change { "the list of devices" } else { "\(change)" }
            return "\(what) after \(Int((at - start).milliseconds)) ms"
        }.joined(separator: ", ")
    }

    func take() -> [Float] {
        heard.withLock { heard in
            defer { heard.samples = [] }
            return heard.samples
        }
    }

    func stop() async {
        await audio.stop()
        tasks.withLock { $0 }.forEach { $0.cancel() }
    }
}

enum PrivateDevice {
    static func make(of device: AudioObject, uid: String) throws -> AudioObject {
        let part = device.uid ?? ""
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Samantha bench", kAudioAggregateDeviceUIDKey: uid, kAudioAggregateDeviceIsPrivateKey: 1,
            kAudioAggregateDeviceMainSubDeviceKey: part, kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: part]],
        ]
        var id = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateAggregateDevice(description as CFDictionary, &id), "making a pretend device")
        let made = AudioObject(id)
        for _ in 0..<100 where made.list(kAudioDevicePropertyStreams).isEmpty { usleep(10_000) }
        return made
    }
}

extension AudioObject {
    var isInUse: Bool { value(kAudioDevicePropertyDeviceIsRunningSomewhere, or: UInt32(0)) != 0 }
    var rate: Double { value(kAudioDevicePropertyNominalSampleRate, or: 0) }

    func setRate(_ wanted: Double) throws {
        var address = Self.address(kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal), value = wanted
        try check(AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Double>.size), &value), "changing the rate")
        for _ in 0..<100 where rate != wanted { usleep(10_000) }
    }

    var isVirtual: Bool { [kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate].contains(value(kAudioDevicePropertyTransportType, or: UInt32(0))) }
}

func check(_ status: OSStatus, _ what: String) throws {
    if status != noErr { throw BenchError("\(what) failed with \(status)") }
}
