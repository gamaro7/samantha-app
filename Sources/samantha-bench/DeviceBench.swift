import AVFoundation
import CoreAudio
import SamanthaCore
import SamanthaSpeech

struct DeviceRun: Codable {
    var problem: String?
    var ready: Double?
    var restarts = 0
    var again: Double?
    var devices = ""
    var formats = ""
    var sound: Heard?
    var room: String?
    var unplugged: String?

    struct Heard: Codable {
        var arrived = 0.0
        var arrivedAfter = 0.0
        var straightIn = 0.0
        var echoBefore = 0.0
        var echoAfter = 0.0
        var yours = 0.0
        var yoursLevel = 0.0
    }
}

@MainActor
enum DeviceBench {
    private static let longest = 15.0, rate = 16_000
    private static let hers = "It is sunny in Vienna today, with a light wind from the north, and the evening stays warm. Tomorrow brings a few clouds in the morning."
    private static let yours = "Samantha, stop for a moment and tell me about the trains."

    static func run(_ options: Options) async throws {
        if !options.string("way", "").isEmpty { return try await tryOut(options) }
        guard await AudioEngine.askForMicrophone() else { throw BenchError("The microphone isn't allowed yet") }
        let isSilent = isSilent(options), chosen = try devices(options, isSilent: isSilent), only = options.string("only", "").split(separator: ",").map(String.init)
        let folder = URL.temporaryDirectory.appending(path: "samantha-devices-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try Recordings.say(hers, "Samantha", to: folder.appending(path: "hers.wav"))
        _ = try Recordings.say(yours, "Daniel", to: folder.appending(path: "yours.wav"))
        print("The Mac's own: \(names(AudioEngine.defaultDevices)). Chosen: \(names([chosen.microphone, chosen.speaker]))")
        if !isSilent {
            for device in Set([chosen.microphone, chosen.speaker]) {
                print("\(device.name) \(try await PretendRoom.givesBack(device) ? "gives back what is played to it" : "gives nothing back, so what arrives there can't be measured")")
            }
        }
        for way in DeviceWay.allCases where only.isEmpty || only.contains(way.rawValue) {
            print("\n\(way.rawValue): \(way.words)")
            var ready = Timings(), failures = 0
            let runs = options.int("runs", 3)
            for number in 1...runs {
                let run = try await launch(way, folder, options)
                if let time = run.ready { ready.add(time) }
                failures += run.problem == nil ? 0 : 1
                print("  \(number): \(describe(run))")
                try await Task.sleep(for: .seconds(1))
            }
            report("\(way.rawValue) starts and stays on its devices", failures == 0, "\(runs - failures) of \(runs) runs, ready in \(ready.summary)")
        }
    }

    private static func isSilent(_ options: Options) -> Bool { !(options.string("silent", "") + options.string("unplug", "")).isEmpty }
    private static func names(_ devices: [AudioObject]) -> String { devices.map(\.name).joined(separator: ", ") }

    private static func devices(_ options: Options, isSilent: Bool) throws -> ChosenDevices {
        let all = AudioObject.system.list(kAudioHardwarePropertyDevices)
        func find(_ key: String) throws -> AudioObject {
            guard let device = all.first(where: { $0.name == options.string(key, "") }) else { throw BenchError("--\(key) has to be one of: \(names(all))") }
            if !isSilent {
                guard device.isVirtual else { throw BenchError("\(device.name) isn't a virtual device, so the test could be heard") }
                guard device.value(kAudioDevicePropertyDeviceIsRunningSomewhere, or: UInt32(0)) == 0 else { throw BenchError("\(device.name) is in use") }
            }
            return device
        }
        return ChosenDevices(microphone: try find("microphone"), speaker: try find("speaker"))
    }

    private static func launch(_ way: DeviceWay, _ folder: URL, _ options: Options) async throws -> DeviceRun {
        let result = folder.appending(path: "result.json"), notes = folder.appending(path: "notes.txt")
        for file in [result, notes] { try? FileManager.default.removeItem(at: file) }
        FileManager.default.createFile(atPath: notes.path, contents: nil)
        let process = Process(), output = try FileHandle(forWritingTo: notes)
        process.executableURL = Bundle.main.executableURL
        process.arguments = ["devices", "--way", way.rawValue, "--result", result.path]
            + ["microphone", "speaker", "silent", "unplug", "echo-after", "noise"].flatMap { key in options.string(key, "").isEmpty ? [] : ["--\(key)", options.string(key, "")] }
        process.standardOutput = output
        process.standardError = output
        try process.run()
        if await !until(seconds: longest, { !process.isRunning }) { process.terminate() }
        process.waitUntilExit()
        if let data = try? Data(contentsOf: result) { return try JSONDecoder().decode(DeviceRun.self, from: data) }
        let lines = ((try? String(contentsOf: notes, encoding: .utf8)) ?? "").split(separator: "\n")
        return DeviceRun(problem: "it ended with \(process.terminationStatus) after: \(lines.first { $0.contains("reason") || $0.contains("Fatal") } ?? lines.last ?? "nothing")")
    }

    private static func describe(_ run: DeviceRun) -> String {
        let start = "ready in \(milliseconds(run.ready)), \(run.restarts) restarts, a second time in \(milliseconds(run.again)). \(run.formats)"
        let sound = run.sound.map { sound in
            """
            her voice arrives \(share(sound.arrived)) alike, \(Int(sound.arrivedAfter)) ms later, and \(decibels(sound.straightIn)) of it goes straight into the chosen microphone
                 her echo: \(decibels(sound.echoBefore)) at the microphone, \(decibels(sound.echoAfter)) after. Your voice: \(share(sound.yours)) alike, \(decibels(sound.yoursLevel))
            """
        }
        return ([run.problem.map { "FAILS: \($0)" }, start, run.devices, sound, run.room, run.unplugged] as [String?]).compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "\n     ")
    }

    private static func milliseconds(_ value: Double?) -> String { value.map { "\(Int($0)) ms" } ?? "no time" }
    private static func share(_ value: Double) -> String { String(format: "%.0f%%", value * 100) }
    private static func decibels(_ value: Double) -> String { String(format: "%.1f dB", value) }

    private static func tryOut(_ options: Options) async throws {
        var run = DeviceRun()
        let result = URL(filePath: options.string("result", "")), isSilent = isSilent(options), unplugs = options.string("unplug", "")
        defer { try? JSONEncoder().encode(run).write(to: result) }
        guard AudioEngine.isMicrophoneAllowed, let way = DeviceWay(rawValue: options.string("way", "")) else { throw BenchError("this can't run by itself") }
        do {
            let chosen = try devices(options, isSilent: isSilent)
            if !unplugs.isEmpty { return try await unplug(unplugs, way, chosen, &run) }
            let rig = try await start(way, chosen, &run)
            defer { rig.stop() }
            if way != .today {
                guard rig.microphone == chosen.microphone, rig.speaker == chosen.speaker else { throw BenchError("it doesn't use the chosen devices") }
            }
            if way != .today, !isSilent {
                guard way == .twoDefault || !playedOn.contains(where: { !$0.isVirtual }) else { throw BenchError("it would be heard") }
                let folder = result.deletingLastPathComponent()
                run.sound = try await talk(
                    rig, chosen, echoAfter: options.int("echo-after", 30), noise: Float(options.int("noise", 1)) / 1_000, try Recordings.read(folder.appending(path: "hers.wav")), try Recordings.read(folder.appending(path: "yours.wav")))
            }
            if isSilent, let microphone = rig.microphone { run.room = try await listen(rig, microphone) }
            rig.stop()
            let second = ContinuousClock.now, other = try way.start(chosen)
            run.again = second.millisecondsToNow
            other.stop()
        } catch {
            run.problem = "\(error)"
        }
    }

    private static func start(_ way: DeviceWay, _ chosen: ChosenDevices, _ run: inout DeviceRun) async throws -> any DeviceRig {
        let start = ContinuousClock.now, rig = try way.start(chosen), settled = ContinuousClock.now + .seconds(1)
        while ContinuousClock.now < settled {
            try await Task.sleep(for: .milliseconds(5))
            if !rig.isRunning {
                (run.restarts, run.ready) = (run.restarts + 1, nil)
                try rig.startAgain()
            } else if run.ready == nil, !rig.heard.read().isEmpty {
                run.ready = start.millisecondsToNow
            }
        }
        run.devices = using(rig)
        run.formats = "Hears \(format(rig.hears)), speaks \(format(rig.speaks))"
        guard rig.isRunning, run.ready != nil else { throw BenchError("no sound came") }
        return rig
    }

    private static func format(_ format: AudioStreamBasicDescription) -> String { "\(Int(format.mSampleRate)) Hz in \(format.mChannelsPerFrame) channels" }

    private static var own: AudioObject? { AudioObject.system.list(kAudioHardwarePropertyProcessObjectList).first { $0.value(kAudioProcessPropertyPID, or: pid_t(0)) == getpid() } }
    private static var playedOn: [AudioObject] { own?.list(kAudioProcessPropertyDevices, in: kAudioObjectPropertyScopeOutput) ?? [] }

    private static func using(_ rig: any DeviceRig) -> String {
        let heardOn = own?.list(kAudioProcessPropertyDevices, in: kAudioObjectPropertyScopeInput) ?? []
        return "set to \(names([rig.microphone, rig.speaker].compactMap(\.self))). macOS has it on \(names(heardOn)) for input and on \(names(playedOn)) for output. The Mac's own: \(names(AudioEngine.defaultDevices))"
    }

    private static func listen(_ rig: any DeviceRig, _ microphone: AudioObject) async throws -> String {
        let raw = RingBuffer(capacity: 1 << 19), after = RingBuffer(capacity: 1 << 19)
        let user = try DeviceUser(microphone) { input, _ in
            raw.write(input, count: input.count)
            return []
        }
        defer { user.stop() }
        _ = rig.heard.read()
        let end = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(20))
            let heard = rig.heard.read()
            after.write(heard, count: heard.count)
        }
        func loudest(_ samples: [Float], at rate: Double) -> Double {
            let half = Int(rate / 2)
            return stride(from: 0, to: samples.count - half, by: half).map { Sound.level(samples[$0..<($0 + half)]) }.max() ?? Sound.level([])
        }
        return "Loudest half second of 5 s: \(decibels(loudest(raw.read(), at: microphone.value(kAudioDevicePropertyNominalSampleRate, or: 0.0)))) at the microphone, \(decibels(loudest(after.read(), at: rig.hears.mSampleRate))) after. None of it is kept"
    }

    private static func talk(_ rig: any DeviceRig, _ chosen: ChosenDevices, echoAfter: Int, noise: Float, _ hers: [Float], _ yours: [Float]) async throws -> DeviceRun.Heard {
        let room = try PretendRoom(chosen, echoAfter: echoAfter, noise: noise)
        defer { room.stop() }
        var result = DeviceRun.Heard()
        rig.voice.say(try Resampler(from: Double(rate), to: PretendRoom.rate).convert(Array(hers.prefix(5 * rate)), isLast: true))
        let clean = try await record(rig, room, seconds: 1.6)
        let sample = Array(hers[(rate / 5)..<(6 * rate / 5)]), arrival = Sound.likeness(of: clean.played, to: sample)
        (result.arrived, result.arrivedAfter) = (arrival.share, Double(arrival.at - rate / 5) / Double(rate) * 1_000)
        result.straightIn = Sound.level(clean.entered.dropFirst(rate / 2))
        if chosen.microphone != chosen.speaker { rig.voice.overhear(room.echo) }
        let echoed = try await record(rig, room, seconds: 3.8)
        result.echoBefore = Sound.level(echoed.entered[(2 * rate)..<(3 * rate)])
        result.echoAfter = Sound.level(echoed.heard[(2 * rate)..<(3 * rate)])
        room.say(try Resampler(from: Double(rate), to: PretendRoom.rate).convert(yours, isLast: true))
        let answered = try await record(rig, room, seconds: 3.5)
        result.yours = Sound.likeness(of: answered.heard, to: Array(yours[(rate / 2)..<(2 * rate)])).share
        result.yoursLevel = Sound.level(answered.heard) - Sound.level(answered.entered)
        return result
    }

    private static func record(_ rig: any DeviceRig, _ room: PretendRoom, seconds: Double) async throws -> (heard: [Float], played: [Float], entered: [Float]) {
        _ = rig.heard.read()
        _ = room.take()
        var heard: [Float] = [], played: [Float] = [], entered: [Float] = []
        let speaker = rig.speaker, end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(20))
            guard rig.speaker == speaker else { throw BenchError("it left the chosen speaker while she spoke") }
            let taken = room.take()
            heard += rig.heard.read()
            played += taken.played
            entered += taken.entered
        }
        func slower(_ samples: [Float], from: Double) throws -> [Float] { try Resampler(from: from, to: Double(rate)).convert(samples, isLast: true) }
        return (try slower(heard, from: rig.hears.mSampleRate), try slower(played, from: PretendRoom.rate), try slower(entered, from: PretendRoom.rate))
    }

    private static func unplug(_ which: String, _ way: DeviceWay, _ chosen: ChosenDevices, _ run: inout DeviceRun) async throws {
        let uid = "samantha-bench-\(getpid())", isMicrophone = which == "microphone", real = isMicrophone ? chosen.microphone : chosen.speaker
        let isPretend = way == .uncancelled, device = isPretend ? try PrivateDevice.make(of: [real], uid: uid) : real
        let rig = try await start(way, ChosenDevices(microphone: isMicrophone ? device : chosen.microphone, speaker: isMicrophone ? chosen.speaker : device), &run)
        defer { rig.stop() }
        let watch = try DeviceListWatch()
        defer { watch.stop() }
        let before = rig.changes.count, left = ContinuousClock.now
        if isPretend { AudioHardwareDestroyAggregateDevice(device.id) }
        guard await until(seconds: 8, { !AudioObject.system.list(kAudioHardwarePropertyDevices).contains(device) }) else { throw BenchError("\(device.name) is still there") }
        let gone = isPretend ? left : ContinuousClock.now
        _ = rig.heard.read()
        try await Task.sleep(for: .seconds(2))
        let samples = rig.heard.read().count
        func times(_ list: [ContinuousClock.Instant]) -> String { list.isEmpty ? "never" : list.map { "\(Int(($0 - gone).milliseconds)) ms" }.joined(separator: ", ") }
        run.unplugged = """
            \(which) gone\(isPretend ? ", pretended" : ""): macOS tells apps after \(times(watch.changes)), the engine after \(times(Array(rig.changes.dropFirst(before)))). \
            It \(rig.isRunning ? "still runs" : "has stopped"), and \(samples) samples came in the 2 s after. Now \(using(rig))
            """
        if isPretend {
            let back = try PrivateDevice.make(of: [real], uid: uid)
            run.unplugged? += ". Back with the same name for macOS and \(back == device ? "the same" : "another") number"
            AudioHardwareDestroyAggregateDevice(back.id)
        }
    }
}

extension AudioObject {
    var name: String { text(kAudioObjectPropertyName) ?? "nothing" }
    var isVirtual: Bool { value(kAudioDevicePropertyTransportType, or: UInt32(0)) == kAudioDeviceTransportTypeVirtual }
}
